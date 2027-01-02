// Explorer et fiche natifs : décodage, état d'ouverture, filtres et liens, sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/Cafes.swift ios/App/Shared/CafeGuide.swift ios/tests/guide-test.swift -o /tmp/guide && /tmp/guide ios/tests/fixtures/cafe-detail.json
import Foundation

@main struct Check {
    static func cafe(_ slug: String = "a", name: String = "Café A (Centre)", tags: String = "[]", status: String = "published",
                     hours: String = #"[{"weekday":0,"opens":"08:30","closes":"18:00"},{"weekday":1,"opens":"08:30","closes":"18:00"}]"#, exceptions: String = "[]", timezone: String? = nil) -> Cafe {
        let json = #"{"id":"\#(slug)","status":"\#(status)","slug":"\#(slug)","name":"\#(name)","address":"Rue Hors-Château 1","lat":50.64,"lon":5.57,"citySlug":"liege","countrySlug":"belgique","quartier":"Le Carré","tags":\#(tags),"hours":\#(hours),"exceptions":\#(exceptions)\#(timezone.map { #","timezone":\#($0)"# } ?? ""),"champInconnu":1}"#
        return try! JSONDecoder().decode(Cafe.self, from: Data(json.utf8))
    }
    static func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    static func eq(_ a: OpenStatus, _ lead: String, _ rest: String?, _ why: String) { precondition(a.lead == lead && a.rest == rest, "\(why) : « \(a.lead) » « \(a.rest ?? "nil") »") }

    /// L'heure est celle de la ville du café, quelle que soit celle du téléphone.
    static func fuseaux() {
        NSTimeZone.default = TimeZone(identifier: "Europe/Brussels")!
        let ny = #""America/New_York""#, tokyo = #""Asia/Tokyo""#, h = "h"
        let a = cafe(timezone: ny), t = cafe(timezone: tokyo)
        // Lundi 21 décembre, 15 h à Bruxelles : 9 h à New York, 23 h à Tokyo.
        let now = at("2026-12-21T14:00:00Z")
        eq(a.status(at: now), "Ouvert", "jusqu’à 18\(h)", "New York, le matin")
        eq(t.status(at: now), "Fermé", "Rouvre demain à 8\(h)30", "Tokyo, le soir")
        precondition(a.isOpen(at: now) && !t.isOpen(at: now) && a.closesIn(at: now) == 540 && t.closesIn(at: now) == nil && t.status(at: now).next == 570)
        eq(a.status(at: at("2026-12-21T09:00:00Z")), "Fermé", "Rouvre à 8\(h)30", "New York dort encore, Bruxelles est ouvert")
        eq(a.status(at: at("2026-12-22T03:00:00Z")), "Fermé", "Rouvre demain à 8\(h)30", "mardi à Bruxelles, encore lundi soir à New York")
        eq(t.status(at: at("2026-12-20T23:45:00Z")), "Ouvert", "jusqu’à 18\(h)", "dimanche à Bruxelles, déjà lundi à Tokyo")
        eq(a.status(at: at("2026-12-21T22:45:00Z")), "Ouvert", "Ferme dans 15 min", "New York, bientôt fermé")
        // La nuit qui passe minuit : lundi 18 h à mardi 2 h.
        let nuit = #"[{"weekday":0,"opens":"18:00","closes":"02:00"}]"#
        for (bar, open, shut) in [(cafe(hours: nuit, timezone: ny), "2026-12-22T06:30:00Z", "2026-12-22T07:00:00Z"), (cafe(hours: nuit, timezone: tokyo), "2026-12-21T16:30:00Z", "2026-12-21T17:00:00Z")] {
            precondition(bar.isOpen(at: at(open)) && bar.closesIn(at: at(open)) == 30 && !bar.isOpen(at: at(shut)) && !bar.status(at: at(shut)).isOpen)
        }
        // Un jour particulier tient au jour de la ville, « ouverts aujourd'hui » aussi.
        let shut = #"[{"date":"2026-12-22","closed":true,"opens":null,"closes":null}]"#, soir = at("2026-12-22T03:00:00Z")
        precondition(cafe(exceptions: shut).comingUp(from: soir) == nil /* « Fermé » le dit déjà */ && cafe(exceptions: shut, timezone: ny).comingUp(from: soir) == "Mardi 22 décembre\u{00A0}: fermé")
        precondition(cafe(exceptions: shut, timezone: tokyo).specialDays(from: at("2026-12-22T15:00:00Z")).isEmpty && cafe(exceptions: shut).specialDays(from: at("2026-12-22T15:00:00Z")).count == 1, "à Tokyo, ce jour est passé")
        precondition(ExploreFilter(tags: ["ouvert"]).apply(to: [cafe(exceptions: shut), cafe(exceptions: shut, timezone: ny)], now: soir).map(\.timezone) == ["America/New_York"])
        precondition(Heure.key(soir) == "2026-12-22" && Heure.key(soir, in: a.calendar) == "2026-12-21" && Heure.weekday(soir, in: a.calendar) == 0 && Heure.long(soir, in: a.calendar) == "lundi 21 décembre")
        // Absent, null, d'un autre type ou inconnu : Bruxelles, et le café reste.
        for zone in [nil, "null", "7", #""""#, #""Mars/Olympus""#] as [String?] {
            let x = cafe(timezone: zone)
            precondition(x.calendar.timeZone.identifier == "Europe/Brussels", "fuseau \(zone ?? "absent")")
            for hour in 0..<48 { let d = at("2026-12-21T00:00:00Z").addingTimeInterval(Double(hour) * 3600); precondition(x.status(at: d) == cafe().status(at: d) && x.isOpen(at: d) == cafe().isOpen(at: d)) }
        }
        // Le détail d'une fiche : son fuseau, sinon celui de la liste.
        let body = { (more: String) in try! JSONDecoder().decode(CafeDetail.self, from: Data(#"{"cafe":{"id":"a","slug":"a","name":"A","address":"x","lat":1,"lon":1,"citySlug":"n","countrySlug":"u"\#(more)}}"#.utf8)).cafe }
        precondition(a.merged(with: body("")).timezone == "America/New_York" && a.merged(with: body(#","timezone":7"#)).timezone == "America/New_York" && cafe().merged(with: body(#","timezone":\#(tokyo)"#)).timezone == "Asia/Tokyo")
        precondition(body(#","timezone":\#(tokyo)"#).standalone?.timezone == "Asia/Tokyo" && body("").standalone?.timezone == nil)

        // Le changement d'heure. Printemps : 2 h devient 3 h (New York le 8 mars, Bruxelles le 29). Automne : 3 h redevient 2 h (Bruxelles le 25 octobre), 2 h redevient 1 h (New York le 1er novembre).
        let samedi = { (closes: String, zone: String?) in cafe(hours: #"[{"weekday":5,"opens":"18:00","closes":"\#(closes)"}]"#, timezone: zone) }
        for (zone, before) in [(ny, "2026-03-08T06:45:00Z"), (nil, "2026-03-29T00:45:00Z")] as [(String?, String)] { // 1 h 45
            let x = samedi("03:00", zone), d = at(before)
            precondition(x.isOpen(at: d) && x.closesIn(at: d) == 15 && x.status(at: d).state == .soon && !x.isOpen(at: d.addingTimeInterval(900)) && !x.status(at: d.addingTimeInterval(900)).isOpen, "nuit de 23 h")
            precondition(samedi("02:30", zone).closesIn(at: d) == 15 && !samedi("02:30", zone).isOpen(at: d.addingTimeInterval(900)), "fermeture à une heure sautée")
        }
        for (zone, first, late, half) in [(ny, "2026-11-01T05:30:00Z", "02:00", "01:30"), (nil, "2026-10-25T00:30:00Z", "03:00", "02:30")] as [(String?, String, String, String)] { // la première fois
            let x = samedi(late, zone), y = samedi(half, zone), d = at(first)
            precondition(x.closesIn(at: d) == 90 && x.status(at: d).state == .open && x.closesIn(at: d.addingTimeInterval(3600)) == 30, "nuit de 25 h")
            for minute in 0..<120 { let e = d.addingTimeInterval(Double(minute) * 60); precondition(!y.isOpen(at: e) && !y.status(at: e).isOpen, "fermé une fois, il ne rouvre pas") }
            precondition(y.isOpen(at: d.addingTimeInterval(-60)) && y.closesIn(at: d.addingTimeInterval(-60)) == 1)
        }
        // Les jours entiers de 23 h et 25 h : ouvert de 8 h 30 à 18 h, la fiche, le widget et le temps restant d'accord à chaque minute.
        let tous = "[" + (0..<7).map { #"{"weekday":\#($0),"opens":"08:30","closes":"18:00"}"# }.joined(separator: ",") + "]"
        for (zone, start) in [(ny, "2026-03-08T00:00:00Z"), (ny, "2026-11-01T00:00:00Z"), (nil, "2026-03-28T22:00:00Z"), (nil, "2026-10-24T21:00:00Z")] as [(String?, String)] {
            let x = cafe(hours: tous, timezone: zone)
            for minute in stride(from: 0, to: 36 * 60, by: 5) {
                let d = at(start).addingTimeInterval(Double(minute) * 60), c = x.calendar.dateComponents([.hour, .minute], from: d), open = (510..<1080).contains(c.hour! * 60 + c.minute!)
                precondition(x.isOpen(at: d) == open && x.status(at: d).isOpen == open && (x.closesIn(at: d) != nil) == open, "\(d)")
                if let next = x.status(at: d).next { precondition(x.isOpen(at: d.addingTimeInterval(Double(next) * 60)) && !x.isOpen(at: d.addingTimeInterval(Double(next) * 60 - 60)), "\(d) : \(next)") }
            }
        }
        // Lu de plusieurs fils à la fois (app, widget, NearbyPlugin).
        let zones = TimeZone.knownTimeZoneIdentifiers
        DispatchQueue.concurrentPerform(iterations: 2000) { i in let z = zones[i % zones.count]; precondition(Cafe.calendar(in: z).timeZone == TimeZone(identifier: z)) }
    }

    static func main() throws {
        // Lundi 21 décembre 2026, heure d'hiver : 09:00Z = 10 h à Bruxelles.
        let c = cafe()
        eq(c.status(at: at("2026-12-21T09:00:00Z")), "Ouvert", "jusqu’à 18h", "ouvert")
        eq(c.status(at: at("2026-12-21T16:45:00Z")), "Ouvert", "Ferme dans 15 min", "bientôt fermé")
        precondition(c.status(at: at("2026-12-21T16:45:00Z")).state == .soon)
        eq(c.status(at: at("2026-12-21T06:00:00Z")), "Fermé", "Rouvre à 8h30", "avant l'ouverture")
        eq(c.status(at: at("2026-12-21T18:00:00Z")), "Fermé", "Rouvre demain à 8h30", "le soir")
        // Copie du téléphone, site injoignable : l'horaire se dit, le présent ne s'affirme pas, et rien ne décompte.
        var copie = c; copie.stale = true
        eq(copie.status(at: at("2026-12-21T16:45:00Z")), "Horaire enregistré\u{00A0}:", "jusqu’à 18h", "bientôt fermé, hors ligne")
        eq(copie.status(at: at("2026-12-21T18:00:00Z")), "Horaire enregistré\u{00A0}:", "fermé, rouvre demain à 8h30", "le soir, hors ligne")
        precondition(copie.status(at: at("2026-12-21T09:00:00Z")).saved && !c.status(at: at("2026-12-21T09:00:00Z")).saved)
        eq(c.status(at: at("2026-12-22T18:00:00Z")), "Fermé", "Rouvre lundi", "mardi soir, fermé jusqu'à lundi")
        precondition(c.status(at: at("2026-12-22T18:00:00Z")).next == (6 * 1440 + 510 - 19 * 60))
        // Heure d'été : 06:45Z = 8 h 45 à Bruxelles en juillet.
        eq(c.status(at: at("2026-07-06T06:45:00Z")), "Ouvert", "jusqu’à 18h", "fuseau de Bruxelles en été")
        eq(cafe(hours: "[]").status(at: at("2026-12-21T09:00:00Z")), "Horaires à confirmer", nil, "sans horaires")
        // Exceptions : fermeture, horaires du jour, férié non confirmé, annonce sans heures.
        eq(cafe(exceptions: #"[{"date":"2026-12-21","closed":true,"opens":null,"closes":null}]"#).status(at: at("2026-12-21T09:00:00Z")), "Fermé", "Rouvre demain à 8h30", "fermeture exceptionnelle")
        eq(cafe(exceptions: #"[{"date":"2026-12-21","closed":false,"opens":"10:00","closes":"12:00"}]"#).status(at: at("2026-12-21T12:00:00Z")), "Fermé", "Rouvre demain à 8h30", "horaires particuliers passés")
        eq(cafe(exceptions: #"[{"date":"2026-12-21","closed":true,"opens":null,"closes":null,"unconfirmed":true}]"#).status(at: at("2026-12-21T09:00:00Z")), "Horaires à confirmer", nil, "férié non confirmé")
        eq(cafe(exceptions: #"[{"date":"2026-12-21","closed":false,"opens":null,"closes":null}]"#).status(at: at("2026-12-21T09:00:00Z")), "Horaires à confirmer", nil, "annonce sans heures")
        eq(cafe(exceptions: #"[{"date":"2026-12-22","closed":true,"opens":null,"closes":null,"unconfirmed":true}]"#).status(at: at("2026-12-21T18:00:00Z")), "Fermé", nil, "veille d'un jour incertain : pas de reprise annoncée")
        // Après minuit : le créneau de la veille court encore.
        let bar = cafe(hours: #"[{"weekday":0,"opens":"18:00","closes":"02:00"}]"#)
        eq(bar.status(at: at("2026-12-22T00:10:00Z")), "Ouvert", "jusqu’à 2h", "bar après minuit")
        // Le temps qu'il reste avant la fermeture : la même lecture que l'état. Rien quand il n'est pas ouvert, ou qu'on ne sait pas.
        precondition(c.closesIn(at: at("2026-12-21T16:45:00Z")) == 15 && c.closesIn(at: at("2026-12-21T09:00:00Z")) == 480 && copie.closesIn(at: at("2026-12-21T16:54:00Z")) == 6)
        precondition(c.closesIn(at: at("2026-12-21T06:00:00Z")) == nil && c.closesIn(at: at("2026-12-21T17:00:00Z")) == nil && cafe(hours: "[]").closesIn(at: at("2026-12-21T09:00:00Z")) == nil)
        precondition(bar.closesIn(at: at("2026-12-22T00:10:00Z")) == 50 && bar.closesIn(at: at("2026-12-21T17:30:00Z")) == 450, "après minuit, et la veille au soir")
        precondition(cafe(status: "temp_closed").closesIn(at: at("2026-12-21T09:00:00Z")) == nil && cafe(status: "closed").closesIn(at: at("2026-12-21T09:00:00Z")) == nil)
        precondition(cafe(exceptions: #"[{"date":"2026-12-21","closed":true,"opens":null,"closes":null,"unconfirmed":true}]"#).closesIn(at: at("2026-12-21T09:00:00Z")) == nil, "férié non confirmé")
        precondition(cafe(hours: #"[{"weekday":0,"opens":"08:00","closes":"12:00"},{"weekday":0,"opens":"12:00","closes":"18:00"}]"#).closesIn(at: at("2026-12-21T10:50:00Z")) == 370, "deux créneaux qui se touchent")
        for minute in stride(from: 0, to: 3 * 1440, by: 7) { // ouvert, et un temps avant la fermeture : toujours ensemble
            let t = at("2026-12-20T00:00:00Z").addingTimeInterval(Double(minute) * 60)
            for one in [c, bar, copie] { precondition(one.status(at: t).isOpen == (one.closesIn(at: t) != nil) && (one.closesIn(at: t) ?? 1) > 0) }
        }
        // Le point focal d'une photo (`focal`, docs/api-mobile.md) : lu de 0 à 1. Absent, null ou illisible : la photo et le café restent, sans point.
        func shot(_ focal: String) -> Cafe? {
            try? JSONDecoder().decode(Cafe.self, from: Data(#"{"id":"p","status":"published","slug":"p","name":"P","address":"Rue P","lat":50.6,"lon":5.5,"citySlug":"liege","countrySlug":"belgique","photo":{"url":"/media/cafes/p/1.webp","thumb":"/media/cafes/p/1.w320.webp"\#(focal)}}"#.utf8))
        }
        precondition(shot(#","focal":{"x":0.25,"y":0}"#)?.photo?.focal == Cafe.Focal(x: 0.25, y: 0) && shot(#","focal":{"x":1,"y":1}"#)?.photo?.focal?.y == 1)
        for odd in ["", #","focal":null"#, #","focal":{"x":0.5}"#, #","focal":"haut""#, #","focal":{"x":1.2,"y":0.5}"#, #","focal":{"x":0.5,"y":-0.1}"#, #","focal":[0.5,0.5]"#] {
            precondition(shot(odd)?.photo?.thumb == "/media/cafes/p/1.w320.webp" && shot(odd)?.photo?.focal == nil, "point focal « \(odd) » : la photo reste, centrée")
        }
        precondition(Cafe.Focal(x: .nan, y: 0.5) == nil && Cafe.Focal(x: 0.5, y: .infinity) == nil)
        eq(bar.status(at: at("2026-12-22T02:00:00Z")), "Fermé", "Rouvre lundi", "bar fermé")
        precondition(cafe(hours: #"[{"weekday":0,"opens":"18:00","closes":"00:00"}]"#).status(at: at("2026-12-21T20:00:00Z")).rest == "jusqu’à minuit")
        precondition(cafe(status: "temp_closed").status(at: Date()).lead == "Temporairement fermé")
        // Le widget garde sa lecture.
        precondition(c.isOpen(at: at("2026-12-21T09:00:00Z")) && !c.isOpen(at: at("2026-12-21T18:00:00Z")))

        // Semaine et jours particuliers.
        precondition(c.week.count == 7 && c.week[0].text == "8h30–18h" && c.week[6].text == "Fermé" && cafe(hours: "[]").week.isEmpty)
        let noel = cafe(exceptions: #"[{"date":"2026-12-20","closed":true,"opens":null,"closes":null},{"date":"2026-12-25","closed":true,"opens":null,"closes":null},{"date":"2026-12-26","closed":true,"opens":null,"closes":null},{"date":"2026-12-27","closed":true,"opens":null,"closes":null},{"date":"2026-12-31","closed":false,"opens":"08:00","closes":"14:00","note":"Réveillon"},{"date":"2027-01-01","closed":true,"opens":null,"closes":null,"unconfirmed":true}]"#)
        let days = noel.specialDays(from: at("2026-12-21T09:00:00Z"))
        precondition(days.map(\.when) == ["du 25 au 27 décembre", "jeudi 31 décembre", "vendredi 1er janvier"], "\(days)")
        precondition(days.map(\.text) == ["Fermé", "8h–14h\u{00A0}· Réveillon", "Jour férié\u{00A0}: horaires à confirmer"], "\(days)")
        // L'état dit déjà « Horaires à confirmer » : la note ne le répète pas, elle passe au jour d'après. Il dit autre chose : elle reste.
        precondition(noel.comingUp(from: at("2027-01-01T09:00:00Z")) == nil, "\(noel.comingUp(from: at("2027-01-01T09:00:00Z")) ?? "")")
        let flou = #"{"date":"2026-12-22","closed":true,"opens":null,"closes":null,"unconfirmed":true}"#
        precondition(cafe(exceptions: "[\(flou),{\"date\":\"2026-12-24\",\"closed\":true,\"opens\":null,\"closes\":null}]").comingUp(from: at("2026-12-22T09:00:00Z")) == "Jeudi 24 décembre\u{00A0}: fermé")
        precondition(cafe(hours: #"[{"weekday":0,"opens":"18:00","closes":"02:00"}]"#, exceptions: "[\(flou)]").comingUp(from: at("2026-12-22T00:10:00Z")) == "Aujourd’hui\u{00A0}: horaires à confirmer", "encore ouvert de la veille : un seul deux-points")

        precondition(noel.comingUp(from: at("2026-12-30T09:00:00Z")) == "Jeudi 31 décembre\u{00A0}: 8h\u{2060}–\u{2060}14h\u{00A0}· Réveillon", "aucun séparateur ne commence une ligne")

        // Une information, pas trois : la plage du jour se tait quand « Ouvert jusqu’à 2h » la dit, et revient quand elle apprend quelque chose.
        let feast = { (slots: String) in cafe(exceptions: "[\(slots)]") }, tard = #"{"date":"2026-12-21","closed":false,"opens":"18:00","closes":"02:00"}"#
        precondition(feast(tard).comingUp(from: at("2026-12-21T19:00:00Z")) == nil && feast(tard).status(at: at("2026-12-21T19:00:00Z")).line == "Ouvert jusqu’à 2h")
        precondition(feast(tard).comingUp(from: at("2026-12-21T12:00:00Z")) == "Aujourd’hui\u{00A0}: 18h\u{2060}–\u{2060}2h", "il ouvre plus tard")
        let deux = feast(#"{"date":"2026-12-21","closed":false,"opens":"10:00","closes":"14:00","note":"Réveillon"},{"date":"2026-12-21","closed":false,"opens":"18:00","closes":"22:00","note":"Réveillon"}"#)
        precondition(deux.comingUp(from: at("2026-12-21T10:00:00Z")) == "Aujourd’hui\u{00A0}: 10h\u{2060}–\u{2060}14h, 18h\u{2060}–\u{2060}22h\u{00A0}· Réveillon", deux.comingUp(from: at("2026-12-21T10:00:00Z")) ?? "rien")
        // Le Péristyle, vendredi 1er janvier : fermé, alors que son vendredi habituel est 10h–18h. La bande « Aujourd’hui » dit le jour, pas la semaine.
        let an = at("2027-01-01T11:00:00Z"), vendredi = #"[{"weekday":4,"opens":"10:00","closes":"18:00"}]"#
        let peristyle = { (e: String, s: String) in cafe(status: s, hours: vendredi, exceptions: "[\(e)]").hours(on: an) }
        precondition(peristyle("", "published") == "10h–18h")
        precondition(peristyle(#"{"date":"2027-01-01","closed":true,"opens":null,"closes":null}"#, "published") == "Fermé")
        precondition(peristyle(#"{"date":"2027-01-01","closed":true,"opens":null,"closes":null,"unconfirmed":true}"#, "published") == "À confirmer")
        precondition(peristyle(#"{"date":"2027-01-01","closed":false,"opens":"12:00","closes":"16:00"}"#, "published") == "12h–16h" && peristyle("", "temp_closed") == "Fermé")
        // « Y aller avec… » : les liens du site, et la dernière app choisie en tête.
        let la = cafe(name: "Café & Co + Pain")
        precondition(Directions.allCases.map { $0.url(la).absoluteString } == ["https://www.google.com/maps/dir/?api=1&destination=50.64,5.57", "https://maps.apple.com/?daddr=50.64,5.57&q=Caf%C3%A9%20%26%20Co%20%2B%20Pain",
                     "https://waze.com/ul?ll=50.64,5.57&navigate=yes", "https://citymapper.com/directions?endcoord=50.64,5.57&endname=Caf%C3%A9%20%26%20Co%20%2B%20Pain"], "\(Directions.allCases.map { $0.url(la) })")
        precondition(Directions.ordered(last: "waze") == [.waze, .google, .apple, .citymapper] && Directions.ordered(last: "") == Directions.allCases)
        // Les heures du site perdent leurs espaces ; VoiceOver lit les mots.
        precondition(Heure.tight("jusqu’à 18\u{202F}h\u{202F}30, puis 2 h et 24 h/24, 8 hommes") == "jusqu’à 18h30, puis 2h et 24h/24, 8 hommes")
        precondition(Heure.spoken("8h30–18h, 1h, 01h15, 2h") == "8 heures 30–18 heures, 1 heure, 01 heure 15, 2 heures", Heure.spoken("8h30–18h, 1h, 01h15, 2h"))

        // Filtres : rien de coché garde tout ; envies cumulées ; recherche sans accents ; ouvert maintenant.
        let list = [c, cafe("b", name: "Matcha Bar", tags: #"["matcha","chiens"]"#, hours: "[]"), cafe("c", name: "Torréfacteur Élan", tags: #"["matcha"]"#)]
        let monday = at("2026-12-21T09:00:00Z")
        precondition(ExploreFilter().isEmpty && ExploreFilter().apply(to: list, now: monday).count == 3)
        precondition(ExploreFilter(tags: ["matcha"]).apply(to: list, now: monday).map(\.slug) == ["b", "c"])
        precondition(ExploreFilter(tags: ["matcha", "chiens"]).apply(to: list, now: monday).map(\.slug) == ["b"])
        precondition(ExploreFilter(tags: ["matcha"], openNow: true).apply(to: list, now: monday).map(\.slug) == ["c"], "horaires inconnus : jamais « ouvert »")
        precondition(ExploreFilter(query: "torrefacteur ELAN").apply(to: list, now: monday).map(\.slug) == ["c"])
        precondition(ExploreFilter(query: "chiens admis").apply(to: list, now: monday).map(\.slug) == ["b"])
        precondition(ExploreFilter(query: "hors chateau").apply(to: list, now: monday).count == 3 && ExploreFilter(query: "cafe zinc").apply(to: list, now: monday).isEmpty)
        precondition(Envies.available(in: list) == ["matcha", "chiens"] && Envies.label("chiens") == "Chiens admis" && Envies.label("neuf") == nil)
        precondition(c.branch == "Centre" && c.shortName == "Café A" && cafe(name: "Sans antenne").branch == nil)

        // Quartiers : du plus fourni au moins fourni, un seul à la fois, combinable avec les envies.
        let q = [c, cafe("b", tags: #"["matcha"]"#), cafe("z", tags: #"["matcha"]"#)].enumerated().map { i, x in
            Cafe(id: x.id, status: x.status, slug: x.slug, name: x.name, address: x.address, lat: x.lat, lon: x.lon, citySlug: x.citySlug, countrySlug: x.countrySlug,
                 hours: x.hours, exceptions: x.exceptions, quartier: i == 0 ? "Centre" : "Outremeuse", tags: x.tags)
        }
        precondition(ExploreFilter.quartiers(in: q) == ["Outremeuse", "Centre"] && ExploreFilter.quartiers(in: list) == ["Le Carré"])
        precondition(ExploreFilter(quartier: "Outremeuse").apply(to: q, now: monday).map(\.slug) == ["b", "z"] && !ExploreFilter(quartier: "Centre").isEmpty)
        precondition(ExploreFilter(query: "zinc", tags: ["matcha"], openNow: true, quartier: "Centre").active == 3, "la feuille compte ce qu'elle contient, sans la recherche")
        precondition(ExploreFilter(tags: ["matcha"], quartier: "Centre").apply(to: q, now: monday).isEmpty)

        fuseaux()

        // Le grain : seuils du site.
        var g = Grain()
        g.scrolled(to: 60, end: 2000); precondition(!g.collapsed, "toujours ouverte en haut de page")
        g.scrolled(to: 130, end: 2000); precondition(g.collapsed, "40 points de descente : repliée")
        g.scrolled(to: 300, end: 2000); g.scrolled(to: 292, end: 2000); precondition(g.collapsed, "8 points de remontée : pas encore")
        g.scrolled(to: 286, end: 2000); precondition(!g.collapsed, "12 points de remontée : rouverte")
        g.scrolled(to: 300, end: 2000); precondition(!g.collapsed); g.scrolled(to: 330, end: 2000); precondition(g.collapsed, "il faut redescendre franchement")
        g.scrolled(to: 2100, end: 2000); g.scrolled(to: 2000, end: 2000); precondition(g.collapsed, "le rebond du bas ne rouvre pas")
        g.scrolled(to: 40, end: 2000); precondition(!g.collapsed)
        var haut = Grain(); haut.scrolled(to: 0, end: 2000); haut.scrolled(to: 84, end: 2000); precondition(haut.collapsed)
        for y in [77.0, 85, 76, 84] { haut.scrolled(to: y, end: 2000); precondition(haut.collapsed, "autour du seuil du haut : aucun va-et-vient") }
        g.scrolled(to: 200, end: 2000, held: true); precondition(!g.collapsed, "rien ne se replie pendant une saisie")
        g.scrolled(to: 400, end: 2000); precondition(g.collapsed); g.open(); precondition(!g.collapsed, "grain touché, ou nouvel écran : rouverte")
        g.scrolled(to: 400, end: 2000); g.scrolled(to: 430, end: 2300); precondition(!g.collapsed, "on repart d'où l'écran se trouve")
        g.scrolled(to: 445, end: 2600); precondition(g.collapsed, "la hauteur estimée d'une liste qui se construit n'empêche pas le repli")

        // Le tampon ne se touche qu'une fois la barre posée ; les mots y sont déjà revenus.
        precondition(Fold(p: 0).open && Fold(p: 0.1).open && [0.15, 0.3, 0.5, 1].allSatisfy { !Fold(p: $0).open }, "un double toucher sur le grain n'ouvre pas le tampon")
        precondition(Fold(p: 0.02).drop == 0 && Fold(p: 0.22).drop == 1 && Fold(p: 0.2).out == 1 && Fold(p: 0.05).into == 0 && Fold(p: 0.26).into == 1 && Fold(p: 0.6).dive == 1 && Fold(p: 0.08).close == 0 && Fold(p: 1).close == 1)

        // Vues de la fiche : selon le menu et la connexion.
        precondition(FicheTab.available(closed: false, signedIn: false) == [.infos, .prix], "invité : pas de journal ; sans carte, la vue des prix le dit")
        precondition(FicheTab.available(closed: false, signedIn: true) == [.infos, .prix, .journal])
        precondition(FicheTab.available(closed: true, signedIn: true) == [.infos, .journal] && FicheTab.available(closed: true, signedIn: false) == [.infos], "fermé pour de bon : ni prix, ni sélecteur pour un invité")
        precondition(FicheTab.prix.label(priced: true) == "Les prix" && FicheTab.prix.label(priced: false) == "Au menu" && FicheTab.journal.label(priced: true) == "Journal")

        // État du membre lu sur le site : cœurs, signet, connexion. Rien de présumé quand une route manque.
        let member = MemberState(cafeId: "a", likes: ["counts": ["a": 5], "liked": ["a"]], favorites: ["signedIn": true, "favorites": ["a", "b"]])
        precondition(member.likes == 5 && member.liked == true && member.signedIn == true && member.favorite == true)
        let guest = MemberState(cafeId: "a", likes: ["counts": [:] as [String: Any], "liked": [] as [String]], favorites: ["signedIn": false, "favorites": [] as [String]])
        precondition(guest.likes == 0 && guest.liked == false && guest.signedIn == false && guest.favorite == nil)
        let old = MemberState(cafeId: "a", likes: ["counts": ["a": 2], "liked": [] as [String]], favorites: nil)
        precondition(old.likes == 2 && old.signedIn == nil && old.favorite == nil, "route des signets absente (404) : état inconnu")
        precondition(MemberState(cafeId: "a", likes: nil, favorites: ["signedIn": true, "favorites": [] as [String]]).favorite == false)
        precondition(MemberState.bookmarkTap(signedIn: false, favorite: nil) == .signIn && MemberState.bookmarkTap(signedIn: true, favorite: true) == .toggle)
        precondition(MemberState.bookmarkTap(signedIn: nil, favorite: nil) == .read && MemberState.bookmarkTap(signedIn: true, favorite: nil) == .read, "état inconnu : on relit avant de basculer")
        precondition(MemberState.heartTap(liked: nil) == .read && MemberState.heartTap(liked: false) == .toggle)
        // Après une bascule : la réponse fait foi ; un refus garde l'ancien état ; une réponse perdue rend l'état inconnu (relu avant de rebasculer).
        precondition(MemberState.afterToggle(status: 200, answer: true, was: false) == true && MemberState.afterToggle(status: 200, answer: false, was: true) == false)
        precondition(MemberState.afterToggle(status: 401, answer: nil, was: true) == true && MemberState.afterToggle(status: 429, answer: nil, was: false) == false && MemberState.afterToggle(status: 404, answer: nil, was: nil) == nil)
        precondition(MemberState.afterToggle(status: nil, answer: nil, was: true) == nil && MemberState.afterToggle(status: nil, answer: nil, was: false) == nil, "réponse perdue : le serveur a peut-être basculé")
        precondition(MemberState.heartTap(liked: MemberState.afterToggle(status: nil, answer: nil, was: false)) == .read && MemberState.bookmarkTap(signedIn: true, favorite: MemberState.afterToggle(status: nil, answer: nil, was: true)) == .read)
        precondition(MemberState.afterToggle(status: 200, answer: nil, was: true) == nil, "200 illisible : inconnu aussi")
        precondition(MemberState.afterToggle(status: 500, answer: nil, was: true) == nil && MemberState.afterToggle(status: 503, answer: nil, was: false) == nil, "5xx : l'écriture a pu avoir lieu")
        precondition(Stack.reveal("a", in: ["a", "liste", "b"]) == ["a"] && Stack.reveal("b", in: ["a", "liste", "b"]) == ["a", "liste", "b"], "fiche déjà dans la pile : ce qui est dessus s'en va")
        precondition(Stack.reveal("c", in: ["a", "b"]) == ["c"] && Stack.reveal("a", in: [String]()) == ["a"])
        precondition(Stack.onTop("a", in: [String]()) == ["a"] && Stack.onTop("a", in: ["liste"]) == ["liste", "a"] && Stack.onTop("a", in: ["a", "liste"]) == ["a"] && Stack.onTop("a", in: ["a"]) == ["a"])
        // Une lecture partie avant une bascule n'écrase pas son résultat.
        var epoch = MemberState.Epoch()
        let started = epoch.count
        precondition(epoch.accepts(readStartedAt: started))
        epoch.toggled()
        precondition(!epoch.accepts(readStartedAt: started) && epoch.accepts(readStartedAt: epoch.count))
        let during = epoch.count // lecture partie pendant la bascule : la réponse de la bascule la périme aussi
        epoch.toggled()
        precondition(!epoch.accepts(readStartedAt: during))
        precondition(FicheTab.available(closed: false, signedIn: old.signedIn == true) == [.infos, .prix], "sans réponse : pas d'onglet Journal")

        // Tampon central : le café de la fiche à l'écran, sinon le sélecteur général.
        let here = CafeRoute(city: "liege", slug: "a"), states = ["a": "published", "ferme": "closed", "pause": "temp_closed"]
        let known = { (r: CafeRoute) in states[r.slug] }
        precondition(StampTarget.resolve(top: nil, status: known) == .picker, "Explorer : « Où es-tu ? »")
        precondition(StampTarget.resolve(top: .cafe(here), status: known) == .cafe(here), "fiche : ce café, sans le redemander")
        precondition(StampTarget.resolve(top: .cafe(CafeRoute(city: "liege", slug: "ferme")), status: known) == .picker, "fermé pour de bon : pas de tampon")
        precondition(StampTarget.resolve(top: .cafe(CafeRoute(city: "liege", slug: "pause")), status: known) == .cafe(CafeRoute(city: "liege", slug: "pause")))
        precondition(StampTarget.resolve(top: .cafe(CafeRoute(city: "liege", slug: "inconnu")), status: known) == .picker, "café pas encore connu : rien de présumé")
        precondition(StampTarget.resolve(top: .list(ListFilter(tag: "matcha")), status: known) == .picker)

        // Attribut ou quartier → liste filtrée → autre fiche → retour pas à pas ; les filtres d'Explorer ne bougent pas.
        let root = ExploreFilter(query: "c", tags: ["brunch"])
        var stack: [Screen] = [.cafe(here)]
        stack.append(.list(ListFilter(tag: "matcha")))
        precondition(ListFilter(tag: "matcha").title == "Matcha" && ListFilter(quartier: "Outremeuse").title == "Outremeuse")
        precondition(ListFilter(tag: "matcha").filter.apply(to: q, now: monday).map(\.slug) == ["b", "z"] && ListFilter(quartier: "Centre").filter.apply(to: q, now: monday).map(\.slug) == ["a"])
        stack.append(.cafe(CafeRoute(city: "liege", slug: "b")))
        stack.removeLast(); precondition(stack.last == .list(ListFilter(tag: "matcha")))
        stack.removeLast(); precondition(stack == [.cafe(here)] && root == ExploreFilter(query: "c", tags: ["brunch"]), "retour à la fiche d'où l'on vient")
        let kept = try JSONDecoder().decode([Screen].self, from: JSONEncoder().encode([Screen.cafe(here), .list(ListFilter(quartier: "Le Carré"))]))
        precondition(kept == [.cafe(here), .list(ListFilter(quartier: "Le Carré"))], "la pile se retrouve après un arrêt en arrière-plan")

        // Le catalogue : un écran de la pile comme un autre. Une pile écrite avant lui, et avant `envie`, se relit.
        precondition(Screen.catalogue.cafe == nil && StampTarget.resolve(top: .catalogue, status: known) == .picker)
        let avant = #"[{"list":{"_0":{"tag":"matcha"}}},{"cafe":{"_0":{"city":"liege","slug":"a"}}}]"#
        let relue = try JSONDecoder().decode([Screen].self, from: Data(avant.utf8))
        precondition(relue == [.list(ListFilter(tag: "matcha")), .cafe(here)], "une ancienne pile se relit")
        let neuve: [Screen] = [.catalogue, .list(ListFilter(envie: "travailler")), .cafe(here)], rendue = try JSONDecoder().decode([Screen].self, from: JSONEncoder().encode(neuve))
        precondition(rendue == neuve)
        let filtre = try JSONDecoder().decode(ExploreFilter.self, from: Data(#"{"query":"a","tags":["matcha"],"openNow":false}"#.utf8))
        precondition(filtre == ExploreFilter(query: "a", tags: ["matcha"]), "un ancien filtre aussi")

        // Les rubriques d'Accueil : les six du site ; « Pour travailler » compte aussi les lieux où travailler ; aucune sous trois cafés.
        precondition(Envies.home.map(\.slug) == ["torrefie-sur-place", "specialite", "brunch", "matcha", "terrasse", "travailler"])
        var bureau = cafe("bureau"); bureau.specialties = ["télétravail"]
        let wifi = cafe("wifi", tags: #"["teletravail"]"#), autre = cafe("autre", tags: #"["brunch"]"#), lieux = [bureau, wifi, autre]
        precondition(ListFilter(envie: "travailler").filter.apply(to: lieux, now: monday).map(\.slug) == ["bureau", "wifi"] && ListFilter(envie: "travailler").title == "Pour travailler")
        precondition(ListFilter(tag: "teletravail").filter.apply(to: lieux, now: monday).map(\.slug) == ["wifi"], "le filtre « Wi-Fi annoncé » reste plus étroit")
        precondition(ListFilter(envie: "partie").filter.apply(to: lieux, now: monday).count == 3 && ListFilter(envie: "partie").title.isEmpty, "une rubrique retirée ne vide pas la liste")
        precondition(Envies.home(in: lieux).isEmpty && Envies.home(in: lieux + [wifi]).map { "\($0.envie.slug) \($0.count)" } == ["travailler 3"])
        precondition(!ListFilter(envie: "brunch").filter.isEmpty && ExploreFilter().isEmpty)

        // Navigation web : pont ou chargement, rattrapage, fin d'un détour par la connexion.
        let u = { (s: String) in URL(string: "https://wheres.coffee" + s)! }, site = "wheres.coffee", offline = URL(string: "capacitor://localhost/offline.html")
        precondition(WebRetry.delivery(fromSystem: true, current: nil, loading: true, loadedOnce: false, site: site) == .bridge, "premier chargement : le pont retient le lien")
        precondition(WebRetry.delivery(fromSystem: true, current: u("/fr/explore/"), loading: false, loadedOnce: true, site: site) == .bridge)
        precondition(WebRetry.delivery(fromSystem: true, current: offline, loading: false, loadedOnce: true, site: site) == .load, "page hors ligne : le pont ne livrerait rien, on charge")
        precondition(WebRetry.delivery(fromSystem: false, current: u("/fr/explore/"), loading: false, loadedOnce: true, site: site) == .bridge)
        precondition(WebRetry.delivery(fromSystem: false, current: u("/fr/explore/"), loading: true, loadedOnce: false, site: site) == .load && WebRetry.delivery(fromSystem: false, current: offline, loading: false, loadedOnce: true, site: site) == .load)
        precondition(WebRetry.shouldReload(target: u("/fr/carte/"), before: u("/fr/explore/"), now: u("/fr/explore/"), loading: false, fromSystem: false), "le routeur du site n'a pas répondu")
        precondition(!WebRetry.shouldReload(target: u("/fr/carte/"), before: u("/fr/explore/"), now: u("/fr/explore/"), loading: false, fromSystem: true), "un lien du système n'est jamais rejoué")
        precondition(!WebRetry.shouldReload(target: u("/fr/favorites/"), before: u("/fr/explore/"), now: u("/fr/connexion/?next=%2Ffr%2Ffavorites%2F"), loading: false, fromSystem: false), "une adresse qui redirige a bougé : on ne la rejoue pas")
        precondition(!WebRetry.shouldReload(target: u("/api/auth/magic-link/verify?token=x"), before: u("/fr/explore/"), now: u("/fr/explore/"), loading: false, fromSystem: false), "jamais sous /api/ : un jeton ne se présente qu'une fois")
        precondition(!WebRetry.shouldReload(target: u("/fr/carte/"), before: u("/fr/explore/"), now: u("/fr/explore/"), loading: true, fromSystem: false), "chargement en cours")
        precondition(!WebRetry.shouldReload(target: u("/fr/carte/"), before: u("/fr/explore/"), now: u("/fr/carte/"), loading: false, fromSystem: false) && WebRetry.shouldReload(target: u("/fr/carte/"), before: nil, now: nil, loading: false, fromSystem: false))
        let cafePath = "/fr/belgique/liege/a/"
        precondition(WebRetry.signIn(path: "/fr/connexion", cafePath: cafePath, isBack: false) == .stay && WebRetry.signIn(path: "/api/auth/callback/google", cafePath: cafePath, isBack: false) == .stay)
        precondition(WebRetry.signIn(path: "/fr/belgique/liege/a", cafePath: cafePath, isBack: false) == .backToFiche, "connecté : le site revient au café, la fiche native reprend")
        precondition(WebRetry.signIn(path: "/fr/explore", cafePath: cafePath, isBack: true) == .backToFiche, "retour explicite à la page d'avant")
        precondition(WebRetry.signIn(path: "/fr/passport", cafePath: cafePath, isBack: false) == .release && WebRetry.signIn(path: "/fr/conditions", cafePath: cafePath, isBack: false) == .release, "l'invité renonce et navigue : pas de retour forcé")

        // Tampon : le passage du jour lu sur le site décide par où passe « Tamponner ».
        let answer = { (s: String) in (try! JSONSerialization.jsonObject(with: Data(s.utf8))) as! [String: Any] }
        let dayOf = { (s: String) in Stamp.Day(answer(s)) }
        let free = dayOf(#"{"signedIn":true,"today":null,"visits":2}"#), visitor = dayOf(#"{"signedIn":false,"today":null,"visits":0}"#)
        let notedDay = dayOf(#"{"signedIn":true,"today":{"id":"v","confirmation":"declared","confirmedAt":null},"visits":1}"#)
        let doneDay = dayOf(#"{"signedIn":true,"today":{"id":"v","confirmation":"confirmed","confirmedAt":1798450000000},"visits":1}"#)
        precondition(free?.confirmed == nil && free?.signedIn == true && notedDay?.confirmed == false && doneDay?.confirmed == true && visitor?.signedIn == false)
        precondition(dayOf(#"{"signedIn":true,"visits":2}"#) == nil && dayOf(#"{"signedIn":true,"today":"oui"}"#) == nil && dayOf(#"{"signedIn":true,"today":[]}"#) == nil && dayOf(#"{"signedIn":false,"today":{"confirmation":"declared"}}"#) == nil, "`today` absent, d'un autre type, ou pour un invité : inexploitable, pas « aucun passage »")
        precondition(dayOf(#"{"cafes":["a"]}"#) == nil && Stamp.Day(nil) == nil && dayOf(#"{"signedIn":true,"today":{"confirmation":"gagné"}}"#) == nil, "ancienne route, panne, réponse inattendue : rien de présumé")
        precondition(Stamp.path(native: true, closed: false, day: free) == .sheet(confirmOnly: false), "membre sans passage du jour : la feuille native")
        precondition(Stamp.path(native: true, closed: false, day: notedDay) == .sheet(confirmOnly: true), "déjà notée : seulement « Confirmer sur place »")
        precondition(Stamp.path(native: true, closed: false, day: doneDay) == .web, "déjà confirmée : « Rebonjour ! » vit sur le site, pas de faux « Tamponné ! »")
        precondition(Stamp.path(native: true, closed: false, day: visitor) == .signIn, "invité : la connexion du site")
        precondition(Stamp.path(native: true, closed: false, day: nil) == .web, "état inconnu : le chemin du site")
        precondition(Stamp.path(native: false, closed: false, day: free) == .web, "WCNativeStamp à faux : comme avant")
        precondition(Stamp.path(native: true, closed: true, day: free) == .web)
        // La V3 ne passe jamais par le site.
        precondition(Stamp.shell(closed: false, day: free) == .sheet(confirmOnly: false) && Stamp.shell(closed: false, day: notedDay) == .sheet(confirmOnly: true) && Stamp.shell(closed: false, day: visitor) == .signIn)
        precondition(Stamp.shell(closed: false, day: doneDay) == .back && Stamp.shell(closed: false, day: nil) == .unknown && Stamp.shell(closed: true, day: free) == .closed, "déjà confirmé, muet, fermé : un état natif chacun")
        // « Rebonjour ! », comme src/lib/rebonjour.ts.
        precondition(doneDay?.confirmedAt == Date(timeIntervalSince1970: 1_798_450_000) && notedDay?.confirmedAt == nil)
        let nine = at("2026-12-28T08:30:00Z") // 9 h 30 à Bruxelles
        let back = { (now: String, held: Bool) in Stamp.Back(first: nine, held: held, now: at(now)) }
        precondition(back("2026-12-28T10:29:00Z", false) == .early && back("2026-12-28T10:30:00Z", false) == .ready && back("2026-12-28T10:30:00Z", true) == .held && back("2026-12-28T23:30:00Z", true) == .stale)
        precondition(Stamp.Back(first: at("2026-12-28T21:30:00Z"), held: false, now: at("2026-12-28T22:00:00Z")) == .tomorrow && Stamp.Back(first: nil, held: false, now: nine) == .held, "les 2 h tombent après minuit ; heure inconnue : rien n'est promis")
        let early = Stamp.Back.early.copy(first: nine).text
        precondition(early.contains("à \(Heure.label(9 * 60 + 30)).") && early.contains("de \(Heure.label(11 * 60 + 30)) pour"), early)
        precondition(Stamp.confirm(locationAllowed: true) == .read && Stamp.confirm(locationAllowed: false) == .askOnSite, "jamais de demande d'autorisation dans la feuille native")
        // Date : vide tant qu'aucun autre jour n'est choisi, le serveur prend le sien ; une feuille ouverte avant minuit ne tamponne pas « hier ».
        let eve = at("2026-12-28T22:59:00Z"), after = at("2026-12-28T23:01:00Z") // 23 h 59 et 0 h 01 à Bruxelles
        precondition(Heure.key(eve) == "2026-12-28" && Heure.key(after) == "2026-12-29")
        // Un soir à New York, déjà demain à Bruxelles : la visite est d'aujourd'hui là-bas.
        let york = Cafe.calendar(in: "America/New_York"), soir = at("2026-12-30T02:00:00Z")
        precondition(Heure.key(soir, in: york) == "2026-12-29" && Stamp.visitedOn(chosen: soir, openedOn: "2026-12-29", in: york) == "" && Stamp.visitedOn(chosen: at("2026-12-28T20:00:00Z"), openedOn: "2026-12-29", in: york) == "2026-12-28")
        precondition(Stamp.Back(first: at("2026-12-29T23:00:00Z"), held: false, now: at("2026-12-30T01:30:00Z"), in: york) == .ready && Stamp.Back(first: at("2026-12-29T22:00:00Z"), held: false, now: at("2026-12-30T01:30:00Z")) == .stale)
        precondition(Stamp.visitedOn(chosen: nil, openedOn: Heure.key(eve)) == "", "rien de choisi : le jour du serveur, avant comme après minuit")
        precondition(Stamp.visitedOn(chosen: eve, openedOn: Heure.key(eve)) == "", "le jour d'ouverture retouché n'est pas « un autre jour »")
        precondition(Stamp.visitedOn(chosen: at("2026-12-20T11:00:00Z"), openedOn: Heure.key(eve)) == "2026-12-20")
        precondition(Stamp.fields(cafeId: "a", next: "/x/", mode: .onsite, visitedOn: Stamp.visitedOn(chosen: nil, openedOn: "2026-12-28"), position: (50.64, 5.57, 12))["visitedOn"] == "")
        // Champs envoyés : ceux du formulaire du site ; la position seulement pour une confirmation du jour.
        let pos = (lat: 50.64, lon: 5.57, accuracy: 12.0)
        let onsite = Stamp.fields(cafeId: "a", next: "/fr/belgique/liege/a/", mode: .onsite, visitedOn: "2026-12-28", position: pos)
        precondition(Set(onsite.keys) == ["cafeId", "next", "mode", "visitedOn", "lat", "lon", "accuracy"] && onsite["mode"] == "onsite" && onsite["lat"] == "50.64" && onsite["accuracy"] == "12.0")
        precondition(Stamp.fields(cafeId: "a", next: "/x/", mode: .declared, visitedOn: "2026-12-28", position: pos)["lat"] == "", "une visite notée n'envoie pas la position")
        precondition(Stamp.fields(cafeId: "a", next: "/x/", mode: .onsite, visitedOn: "2026-12-20", position: nil)["lon"] == "" && Stamp.fields(cafeId: "a", next: "/x/", mode: .onsite, visitedOn: "2026-12-20", position: pos)["visitedOn"] == "2026-12-20")
        // Un seul envoi à la fois.
        var flow = Stamp.Flow()
        precondition(flow.begin(locating: true) && flow.busy && !flow.begin(locating: true) && !flow.begin(locating: false), "deux touchers : un seul départ")
        flow.located(); precondition(flow.phase == .sending && !flow.begin(locating: false))
        flow.failed(); precondition(flow.begin(locating: false), "après un échec, on peut réessayer")
        // « Vérifier » relit, sans jamais rouvrir l'envoi tant que le site n'a rien dit.
        var perdu = Stamp.Flow(); _ = perdu.begin(locating: false); perdu.lostAnswer()
        precondition(!perdu.recheck(), "une relecture à la fois")
        perdu.checked(.site); precondition(perdu.phase == .lost && !perdu.begin(locating: false) && perdu.recheck() && perdu.phase == .checking && !perdu.begin(locating: false))
        perdu.checked(.retry); precondition(perdu.begin(locating: false), "le site dit que rien n'est enregistré : on peut renvoyer")
        flow.finished(); precondition(!flow.begin(locating: false) && !flow.busy, "le ticket est là : plus d'envoi")
        // Réponse perdue : pas d'envoi à l'aveugle, on relit d'abord le passage du jour.
        var blind = Stamp.Flow()
        precondition(blind.begin(locating: false)); blind.lostAnswer()
        precondition(blind.busy && !blind.begin(locating: false) && !blind.begin(locating: true), "pendant la relecture : aucun envoi")
        precondition(Stamp.afterLost(day: nil, otherDate: false) == .site && Stamp.afterLost(day: visitor, otherDate: false) == .site, "relecture impossible, session perdue : le site")
        precondition(Stamp.afterLost(day: free, otherDate: true) == .site && Stamp.afterLost(day: doneDay, otherDate: true) == .site, "autre date : la route ne parle que d'aujourd'hui")
        precondition(Stamp.afterLost(day: free, otherDate: false) == .retry && Stamp.afterLost(day: notedDay, otherDate: false) == .recorded(confirmed: false) && Stamp.afterLost(day: doneDay, otherDate: false) == .recorded(confirmed: true))
        precondition(Stamp.afterLost(day: free, otherDate: false, dayChanged: true) == .site && Stamp.afterLost(day: doneDay, otherDate: false, dayChanged: true) == .site, "minuit passé depuis l'envoi : « rien aujourd'hui » ne dit rien de la visite d'hier")
        var stuck = blind; stuck.checked(.site)
        precondition(stuck.phase == .lost && !stuck.busy && !stuck.begin(locating: false), "toujours inconnu : jamais de nouvel envoi, la feuille n'est pas bloquée pour autant")
        var again = blind; again.checked(.retry); precondition(again.begin(locating: true), "rien d'enregistré aujourd'hui : un nouvel essai, le serveur fusionne")
        var half = blind; half.checked(.recorded(confirmed: false)); precondition(half.begin(locating: true), "notée : il reste à confirmer")
        var full = blind; full.checked(.recorded(confirmed: true)); precondition(full.phase == .done && !full.begin(locating: false))
        // Échecs : jamais partie, on réessaie ; sans réponse, ou panne après l'envoi, on ne sait pas ; un refus net permet de réessayer.
        precondition(Stamp.Failure.from(sent: false, status: nil) == .retry(Stamp.Failure.notReady), "jamais partie (la page charge, hors ligne) : pas « peut-être enregistrée »")
        precondition(Stamp.Failure.from(status: nil) == .lost(Stamp.Failure.unknown) && Stamp.Failure.from(status: 503) == .lost(Stamp.Failure.unknown) && Stamp.Failure.from(status: 500) == .lost(Stamp.Failure.unknown))
        precondition(Stamp.Failure.from(status: 401) == .signIn && Stamp.Failure.from(status: 429) == .retry(Stamp.Failure.busy) && Stamp.Failure.from(status: 422) == .retry(Stamp.Failure.other))
        // L'intention de tamponner suit le détour par la connexion : elle ne rouvre que la feuille de sa fiche, à l'écran.
        let detourA = Detour(cafe: c, from: nil, endsOnCafe: true, stamp: true)
        precondition(detourA.reopensStamp(after: .backToFiche, top: .cafe(c.route), showsWeb: false))
        precondition(!detourA.reopensStamp(after: .backToFiche, top: .cafe(CafeRoute(city: "liege", slug: "b")), showsWeb: false), "la fiche de B à l'écran : la feuille de A ne s'ouvre pas")
        precondition(!detourA.reopensStamp(after: .release, top: .cafe(c.route), showsWeb: false) && !detourA.reopensStamp(after: .stay, top: .cafe(c.route), showsWeb: false) && !detourA.reopensStamp(after: .backToFiche, top: .cafe(c.route), showsWeb: true))
        // Tampon demandé depuis Explorer (café proche) par un invité : la fiche se pose avant la connexion, la reprise la retrouve au-dessus.
        let fromExplore: [Screen] = Stack.onTop(.cafe(c.route), in: []), fromList: [Screen] = Stack.onTop(.cafe(c.route), in: [.list(ListFilter(tag: "matcha"))])
        precondition(detourA.reopensStamp(after: .backToFiche, top: fromExplore.last, showsWeb: false) && detourA.reopensStamp(after: .backToFiche, top: fromList.last, showsWeb: false))
        precondition(!detourA.reopensStamp(after: .backToFiche, top: nil, showsWeb: false), "sans la fiche posée, l'intention serait perdue")
        precondition(Stamp.linkCloses(busy: false) && !Stamp.linkCloses(busy: true), "un lien reçu ferme la feuille, sauf pendant un envoi")
        precondition(!Detour(cafe: c, from: nil, endsOnCafe: true).reopensStamp(after: .backToFiche, top: .cafe(c.route), showsWeb: false), "connexion pour le signet : pas de feuille")
        // Ticket : seulement ce que la réponse contient.
        let stamped = Stamp.Ticket(answer(#"{"visit":{"id":"01JVISIT","cafeId":"a","visitedOn":"2026-12-28","confirmation":"confirmed","confirmedAt":1798450000000},"back":false,"newBadges":["first-sip","premier-tampon"],"woffees":130,"confirmed":true,"secrets":0,"ticket":{"status":"confirmed","from":1798450000000,"to":1798450002000,"lines":[{"label":"Nouveau café confirmé sur place","amount":30},{"label":"Sticker First Sip","amount":50}],"total":80,"back":false,"context":["Liège entre dans ton passeport."],"week":[],"quest":null,"next":null,"review":20,"visitsHere":1,"visit":{"id":"01JVISIT","drink":null}}}"#))!
        precondition(stamped.status == .confirmed && stamped.title == "Tamponné\u{00A0}!" && stamped.woffees == 130 && stamped.lines.count == 2 && stamped.lines[0].amount == 30 && stamped.visitsHere == 1 && stamped.stickers == 2 && stamped.context.count == 1 && stamped.confirmedAt != nil)
        precondition(stamped.fresh && !stamped.back, "confirmée par cette requête : cachet et vibration")
        // Tampon du jour déjà confirmé (heure du premier tampon, hors de la fenêtre) : le serveur répond « confirmed », rien de nouveau.
        let stale = Stamp.Ticket(answer(#"{"visit":{"id":"01JVISIT","confirmedAt":1798440000000},"back":false,"newBadges":[],"woffees":0,"confirmed":true,"ticket":{"status":"confirmed","from":1798450000000,"to":1798450002000,"lines":[],"back":false,"context":[]}}"#))!
        precondition(!stale.fresh && stale.title == "Déjà tamponné" && stale.text.contains("déjà confirmée"), "ni cachet ni « Tamponné ! »")
        // Retour le même jour : « Rebonjour ! », sticker gagné ou déjà gagné, jamais le cachet.
        // Le bouton de la fiche : confirmée et rien d'autre à prendre, on la revoit ; il ne redit jamais « Tamponner ».
        let prise = Date(timeIntervalSince1970: 1_798_450_000), dayAt = { (c: String) in Stamp.Trace(Stamp.Day(["signedIn": true, "today": ["id": "V", "confirmation": c, "confirmedAt": prise.timeIntervalSince1970 * 1000]]), now: prise) }
        let later = prise.addingTimeInterval(Stamp.Back.gap)
        precondition(Stamp.act(nil, held: false, now: prise) == .stamp && Stamp.act(dayAt("declared"), held: false, now: prise) == .stamp, "pas de visite, ou seulement notée : elle se tamponne")
        precondition(Stamp.act(dayAt("confirmed"), held: false, now: prise.addingTimeInterval(60)) == .review && Stamp.act(dayAt("confirmed"), held: true, now: later) == .review, "déjà confirmée")
        precondition(Stamp.act(dayAt("confirmed"), held: false, now: later) == .again && Stamp.act(dayAt("confirmed"), held: false, now: prise.addingTimeInterval(86400)) == .stamp, "« Rebonjour ! » deux heures après ; le lendemain, un nouveau tampon")
        let tokyo = Cafe.calendar(in: "Asia/Tokyo"), alors = Stamp.Trace(Stamp.Day(["signedIn": true, "today": ["id": "V", "confirmation": "confirmed", "confirmedAt": prise.timeIntervalSince1970 * 1000]]), now: prise, in: tokyo), minuit = prise.addingTimeInterval(6 * 3600)
        precondition(Stamp.act(alors, held: true, now: prise) == .review && Stamp.act(alors, held: true, now: minuit) == .stamp && Stamp.act(dayAt("confirmed"), held: true, now: minuit) == .review, "le lendemain est celui de la ville du café : Tokyo avant Bruxelles")
        // La trace du jour, sur la fiche : elle ne vaut que ce jour-là, à Bruxelles, et seulement si le site a donné de quoi la dater.
        let noon = Date(timeIntervalSince1970: 1_798_450_000), mark = Stamp.Trace(stamped, now: noon)!
        precondition(stamped.visitedOn == "2026-12-28" && mark.confirmed && mark.id == "01JVISIT" && mark.text.hasPrefix("Passage confirmé aujourd’hui à 10") && mark.holds(noon) && !mark.holds(noon.addingTimeInterval(86400)), mark.text)
        precondition(Stamp.Trace(stamped, now: noon.addingTimeInterval(86400)) == nil, "une visite d'un autre jour ne laisse pas de trace aujourd'hui")
        let seenDay = Stamp.Trace(dayOf(#"{"signedIn":true,"today":{"id":"01J","confirmation":"declared","confirmedAt":null}}"#), now: noon)
        precondition(seenDay?.text == "Passage noté aujourd’hui" && seenDay?.confirmed == false)
        precondition(Stamp.Trace(dayOf(#"{"signedIn":true,"today":{"confirmation":"confirmed"}}"#), now: noon) == nil && Stamp.Trace(dayOf(#"{"signedIn":true,"today":null}"#), now: noon) == nil && Stamp.Trace(nil as Stamp.Day?, now: noon) == nil, "sans identifiant ni passage : rien")
        let wonBack = Stamp.Ticket(answer(#"{"visit":{"id":"01JVISIT","confirmedAt":1798440000000},"back":true,"newBadges":["rebonjour"],"woffees":50,"confirmed":true,"ticket":{"status":"confirmed","from":1798450000000,"to":1798450002000,"lines":[{"label":"Sticker Rebonjour !","amount":50}],"back":true,"context":[]}}"#))!
        precondition(wonBack.back && wonBack.wonBack && !wonBack.fresh && wonBack.title == "Rebonjour\u{00A0}!" && wonBack.text == "Tu as gagné ce sticker." && wonBack.stickers == 1)
        let backAgain = Stamp.Ticket(answer(#"{"visit":{"id":"01JVISIT","confirmedAt":1798440000000},"back":true,"newBadges":[],"woffees":0,"confirmed":true,"ticket":{"status":"confirmed","from":1798450000000,"to":1798450002000,"lines":[],"back":false,"context":[]}}"#))!
        precondition(backAgain.back && !backAgain.wonBack && !backAgain.fresh && backAgain.title == "Rebonjour\u{00A0}!" && backAgain.text.contains("déjà tamponné"))
        precondition(stamped.url(cafe: c.url)?.absoluteString == "https://wheres.coffee/fr/belgique/liege/a/?visite=confirmed&ticket=1798450000000-1798450002000-01JVISIT#ticket")
        let far = Stamp.Ticket(answer(#"{"visit":{"id":"01JV2","confirmedAt":null},"woffees":0,"confirmed":false,"newBadges":[],"ticket":{"status":"far","from":1,"to":2,"lines":[],"context":[]}}"#))!
        precondition(far.status == .far && far.title == "Pas confirmée" && far.text.contains("reste notée") && far.woffees == 0 && far.lines.isEmpty && far.visitsHere == nil && far.stickers == 0)
        precondition(Stamp.Ticket(answer(#"{"visit":{"id":"01JV3"},"woffees":10,"confirmed":false,"ticket":{"status":"declared","from":1,"to":2}}"#))?.title == "Visite notée")
        precondition(Stamp.Ticket(answer(#"{"visit":{"id":"x"},"ticket":{"status":"gagné","from":1,"to":2}}"#)) == nil && Stamp.Ticket(answer(#"{"ok":true}"#)) == nil, "réponse inattendue : pas de ticket deviné")
        precondition(Stamp.Ticket(answer(#"{"visit":{"id":"x&next=//mal"},"ticket":{"status":"confirmed","from":1,"to":2}}"#)) == nil, "un identifiant qui n'en est pas un ne finit pas dans une adresse")
        // La suite, sous le billet : ce que le serveur dit, dans l'ordre du site, et seulement un lien que l'app sait suivre chez elle.
        ClubScreen.countries = ["belgique"]; ClubScreen.cities = ["liege"]
        let suite = { (rest: String) in Stamp.Ticket(answer(#"{"visit":{"id":"01JV4"},"woffees":30,"confirmed":true,"ticket":{"status":"confirmed","from":1,"to":2,"# + rest + "}}"))!.then }
        let goal = #""next":{"text":"Plus qu’un café à Liège pour décrocher le sticker Bronze !","href":"/fr/belgique/liege/?nonvisites=1#toutes","cta":"Voir les cafés qui comptent"}"#
        let quest = #""quest":{"label":"Retourne dans un café de ton passeport.","href":"/fr/passport/journal/?vue=cafes","cta":"Voir mes cafés"}"#
        let first = suite(goal + "," + quest + #","review":20"#)
        precondition(first?.text == "Plus qu’un café à Liège pour décrocher le sticker Bronze !" && first?.cta == "Voir les cafés qui comptent" && first?.way == .site("/fr/belgique/liege/?nonvisites=1#toutes"), "le sticker à portée d'abord, avec les mots du serveur")
        let second = suite(#""next":null,"# + quest + #","review":20"#)
        precondition(second?.text == "Quête de la semaine\u{00A0}: Retourne dans un café de ton passeport." && second?.cta == "Voir mes cafés" && second?.way == .site("/fr/passport/journal/?vue=cafes"), "puis la quête encore ouverte")
        let third = suite(#""next":null,"quest":null,"review":20"#)
        precondition(third?.text == nil && third?.cta == "Donner mon avis" && third?.way == .review, "puis l'avis")
        precondition(suite(#""next":null,"quest":null,"review":null"#) == nil && suite(#""lines":[]"#) == nil && suite(#""review":0"#) == nil, "rien à dire : rien")
        precondition(stamped.then?.way == .review && far.then == nil)
        // Un lien sans écran dans l'app, d'une autre origine, ou dont un filtre ne s'appliquerait pas : il ne s'affiche pas, le suivant prend sa place.
        for href in ["/fr/belgique/namur/?nonvisites=1#toutes", "https://ailleurs.example/fr/explore/", "//ailleurs.example/fr/explore/", "/fr/explore/?tag=inconnu&nonvisites=1", "/fr/classement/", "/fr/boutique/", ""] {
            let other = suite(#""next":{"text":"Encore 2 pour Tour de Liège.","href":""# + href + #"","cta":"Explorer"},"# + quest)
            precondition(other?.way == .site("/fr/passport/journal/?vue=cafes"), "pas d'écran natif : \(href)")
            precondition(suite(#""next":{"text":"Encore 2 pour Tour de Liège.","href":""# + href + #"","cta":"Explorer"},"quest":null,"review":null"#) == nil, "et rien d'autre à dire : rien, \(href)")
        }
        for href in ["/fr/explore/", "/fr/explore/?tag=specialty&nonvisites=1", "/fr/explore/?q=Outremeuse&nonvisites=1", "/fr/belgique/liege/?tag=matcha&nonvisites=1#toutes", "/fr/passport/journal/?vue=cafes"] {
            precondition(Stamp.Ticket.Then.native(href), "un écran de l'app : \(href)")
        }
        precondition(suite(#""next":{"text":"","href":"/fr/explore/","cta":"Explorer"},"review":20"#)?.way == .review && suite(#""quest":{"label":"Tamponne un café.","href":"/fr/explore/"},"review":20"#)?.way == .review, "une phrase ou un lien sans ses mots ne s'invente pas")
        // Le ticket pose déjà une question : le bon à déclarer, la question du site. La suite attend.
        let all = goal + "," + quest + #","review":20,"#
        precondition(suite(all + #""bon":{"id":"b1","title":"Un filtre offert"}"#) == nil, "le bon d'abord")
        precondition(suite(all + #""question":{"field":"terrace","cafeId":"a","weekday":1}"#) == nil, "la question d'abord")
        precondition(suite(all + #""question":{"field":"inconnu","cafeId":"a","weekday":1}"#)?.way == first?.way, "une question que l'app ne pose pas ne retient rien")
        ClubScreen.countries = []; ClubScreen.cities = []
        // Cafés proches du tampon central : même règle que /api/nearby.
        let dist = ["a": 40.0, "b": 120.0, "z": 600.0, "ferme": 10.0]
        let around = [c, cafe("b"), cafe("z"), cafe("ferme", status: "closed")]
        let near = Stamp.nearby(around, meters: { dist[$0.slug]! }, accuracy: 20)
        precondition(near.map(\.cafe.slug) == ["a", "b"] && Stamp.direct(near) == nil, "deux cafés à portée : on laisse choisir")
        precondition(Stamp.direct(Stamp.nearby([c, cafe("z")], meters: { dist[$0.slug]! }, accuracy: 20))?.slug == "a", "un seul à portée : sa feuille")
        // « Où es-tu ? » : tous les cafés, du plus proche au plus loin ; sans position, ou loin de tous, par nom et sans distance.
        let trois = [cafe("x", name: "Zinc"), cafe("y", name: "Bar"), cafe("w", name: "Moka")], loin = ["x": 40.0, "y": 9000, "w": 300]
        precondition(Stamp.ranked(trois, meters: { loin[$0.slug]! }).map(\.cafe.slug) == ["x", "w", "y"] && Stamp.ranked(trois, meters: { loin[$0.slug]! })[1].meters == 300)
        for far in [nil, { _ in 50_000 }] as [((Cafe) -> Double)?] { precondition(Stamp.ranked(trois, meters: far).map(\.cafe.slug) == ["y", "w", "x"] && Stamp.ranked(trois, meters: far).allSatisfy { $0.meters == nil }) }
        let none = Stamp.nearby([cafe("z")], meters: { dist[$0.slug]! }, accuracy: 20)
        precondition(none.isEmpty && Stamp.direct(none) == nil, "aucun à portée : on cherche, on ne propose pas un café lointain")
        precondition(Stamp.nearby(around, meters: { dist[$0.slug]! }, accuracy: 400).isEmpty, "position trop vague : rien")

        // Bornes : 150 m et une précision de 150 m confirment, 151 non (collection.ts : VISIT_RADIUS_M, MAX_ACCURACY_M).
        precondition(Stamp.radius == 150 && Stamp.maxAccuracy == 150)
        precondition(Stamp.usable(accuracy: 0) && Stamp.usable(accuracy: 150) && !Stamp.usable(accuracy: -1) && !Stamp.usable(accuracy: .nan), "précision négative : mesure invalide")
        precondition(Stamp.nearby([c], meters: { _ in 10 }, accuracy: -1).isEmpty)
        let edge = { (m: Double, acc: Double) in Stamp.nearby([c, cafe("z")], meters: { $0.slug == "a" ? m : 5000 }, accuracy: acc) }
        precondition(Stamp.direct(edge(150, 150))?.slug == "a", "150 m, précision 150 m : à portée")
        precondition(Stamp.direct(edge(151, 150)) == nil && edge(151, 150).isEmpty, "151 m : hors de portée")
        precondition(edge(150, 151).isEmpty && edge(10, 150.5).isEmpty, "précision de 151 m : rien")
        precondition(Stamp.nearby([c, cafe("b")], meters: { $0.slug == "a" ? 150 : 151 }, accuracy: 20).map(\.cafe.slug) == ["a"], "à 151 m, un second café n'entre pas dans le choix")

        // Liens du site.
        let link = { (s: String) in SiteLink(URL(string: s)!) }
        precondition(link("https://wheres.coffee/fr/belgique/liege/the-coffee-liege-yosh-club/") == .cafe(CafeRoute(city: "liege", slug: "the-coffee-liege-yosh-club")))
        precondition(link("https://wheres.coffee/fr/belgique/liege/the-coffee-liege-yosh-club/?tampon=1") == .web, "V2 : le tampon reste au site ; en V3, CafeAsk")
        precondition(link("https://wheres.coffee/fr/explore/") == .explore(nil))
        precondition(link("https://wheres.coffee/fr/explore/?tag=matcha&tag=maintenant&q=carr%C3%A9") == .explore(ExploreFilter(query: "carré", tags: ["matcha"], openNow: true)))
        precondition(link("https://wheres.coffee/fr/explore/?tag=ouvert") == .explore(ExploreFilter(tags: ["ouvert"])) && link("https://wheres.coffee/fr/explore/?tag=matcha&tag=demain") == .explore(ExploreFilter(tags: ["matcha", "demain"])))
        precondition(link("https://wheres.coffee/fr/explore/?tri=likes&utm_source=x") == .explore(ExploreFilter(tri: .likes)) && link("https://wheres.coffee/fr/explore/?tri=inconnu") == .explore(nil) && link("https://wheres.coffee/fr/explore/?q=a&nonvisites=1") == .explore(ExploreFilter(query: "a", tags: ["nonvisites"])))
        precondition(link("https://wheres.coffee/fr/explore/?q=Le+Carr%C3%A9&nonvisites=1") == .explore(ExploreFilter(query: "Le Carré", tags: ["nonvisites"])), "le « + » d'un lien du site est une espace")
        precondition(link("https://wheres.coffee/fr/explore/?tag=inconnu&tag=matcha") == .explore(ExploreFilter(tags: ["matcha"])) && link("https://wheres.coffee/fr/passport/") == .web)
        let unserved = { (s: String) in SiteLink.unserved(URL(string: "https://wheres.coffee/fr/" + s)!) }
        precondition(unserved("explore/?tag=inconnu") != nil && unserved("carte/?tag=inconnu&tag=matcha") != nil && unserved("explore/?tri=likes") == nil && unserved("explore/?tag=maintenant&tag=demain&nonvisites=1&q=a") == nil && unserved("explore/") == nil, "ce qui n'est pas appliqué se dit")
        // Une ville filtrée : l'Accueil, tant que le guide n'a qu'elle. Un café d'un pays inconnu n'en est pas un.
        ClubScreen.countries = ["belgique"]; ClubScreen.cities = ["liege"]
        precondition(link("https://wheres.coffee/fr/belgique/liege/?nonvisites=1#toutes") == .explore(ExploreFilter(tags: ["nonvisites"])) && link("https://wheres.coffee/fr/belgique/liege/?tag=matcha&q=Carr%C3%A9") == .explore(ExploreFilter(query: "Carré", tags: ["matcha"])))
        precondition(link("https://wheres.coffee/fr/belgique/namur/?tag=matcha") == .web && link("https://wheres.coffee/fr/belgique/liege/#toutes") == .web && link("https://wheres.coffee/fr/profil/gestion/contributions/") == .web)
        precondition(link("https://wheres.coffee/fr/belgique/namur/ailleurs/") == .cafe(CafeRoute(city: "namur", slug: "ailleurs")), "un café hors de la liste garde sa fiche")
        ClubScreen.cities = ["liege", "namur"]
        precondition(link("https://wheres.coffee/fr/belgique/liege/?tag=matcha") == .web, "deux villes : Accueil montrerait les deux")
        ClubScreen.countries = []; ClubScreen.cities = []

        // « Pas encore visités », « Ouverts aujourd'hui », « Ouverts demain ».
        let lundi = at("2026-12-21T09:00:00Z"), jour = #"[{"date":"2026-12-22","closed":true,"opens":null,"closes":null}]"#
        let ids = { (tag: String, list: [Cafe]) in ExploreFilter(tags: [tag]).apply(to: list, now: lundi).count }
        precondition(ids("ouvert", [cafe()]) == 1 && ids("demain", [cafe()]) == 1 && ids("demain", [cafe(exceptions: jour)]) == 0 && ids("ouvert", [cafe(exceptions: jour)]) == 1)
        var vu = cafe(), neuf = cafe(); vu.unvisited = false; neuf.unvisited = true
        precondition(ids("nonvisites", [vu, neuf]) == 1 && ids("nonvisites", [cafe(), cafe()]) == 0, "visites pas lues : aucun café n'est dit nouveau")
        let voulu = ExploreFilter(query: "a", tags: ["nonvisites", "matcha"])
        precondition(voulu.saved == ExploreFilter(query: "a", tags: ["matcha"]) && Envies.available(in: [neuf]).allSatisfy { $0 != "nonvisites" }, "rien du passeport sur le disque")
        precondition(link("https://wheres.coffee/en/explore/") == .web && link("https://exemple.org/fr/explore/") == .web && link("https://wheres.coffee/fr/belgique/liege/") == .web)

        // Détail : la fixture du contrat, puis une réponse abîmée.
        let fixture = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "ios/tests/fixtures/cafe-detail.json"))
        let d = try JSONDecoder().decode(CafeDetail.self, from: fixture)
        precondition(d.cafe.found == ["matcha latte", "cookies"])
        let dup = try JSONDecoder().decode(CafeDetail.self, from: Data(#"{"cafe":{"id":"x","slug":"x","name":"X","tags":[{"tag":"matcha","label":"Matcha"},{"tag":"patisserie","label":"Pâtisserie"}],"specialties":["matcha","patisserie","Iced latte","iced latte"]}}"#.utf8))
        precondition(dup.cafe.found == ["Iced latte"], "ni la casse ni les accents ne font un doublon : \(dup.cafe.found)")
        precondition(d.cafe.branch == "Yosh Club" && d.cafe.photos?.count == 2 && d.cafe.tags?.first?.label == "Matcha" && d.cafe.links?.facebook == nil)
        precondition(d.cafe.menu?.sections?.first?.items?.map { $0.price ?? "" } == ["2,80\u{A0}€", "4,00\u{A0}€", "4,50\u{A0}€"], "\(d.cafe.menu?.sections?.first?.items?.map { $0.price ?? "" } ?? [])")
        precondition(d.cafe.menu?.sections?.last?.items?.last?.price == nil)
        precondition(d.stickerURL?.absoluteString == "https://wheres.coffee/brand/stickers/png/partenaires/sticker-yoshclub.png")
        let gone = try JSONDecoder().decode(CafeDetail.self, from: Data(#"{"v":1,"cafe":{"id":"x","slug":"x","name":"X","status":"closed","open":{"state":"closed_for_good","lead":"Fermé définitivement","rest":null}}}"#.utf8))
        precondition(gone.cafe.standalone == nil && d.cafe.standalone?.route == CafeRoute(city: "liege", slug: "the-coffee-liege-yosh-club") && d.cafe.standalone?.photo?.author == "Quentin")
        precondition(gone.serverStatus.state == .closedForGood && gone.serverStatus.rest == nil && gone.isStale(at: Date()))
        precondition(Site.media(d.cafe.photos?.first?.thumb)?.absoluteString == "https://wheres.coffee/media/cafes/01MA9N5CG0D4TBRYV3KJF0Y3E6/5.w320.webp")
        precondition(OpenStatus(state: .open, lead: "Ouvert", rest: "jusqu’à 18 h").line == "Ouvert jusqu’à 18 h" && OpenStatus(state: .closed, lead: "Fermé", rest: "Rouvre à 8 h").line == "Fermé\u{00A0}· Rouvre à 8 h" && OpenStatus.tempClosed.line == "Temporairement fermé", "un trait, ou deux phrases")
        precondition(d.serverStatus == OpenStatus(state: .open, lead: "Ouvert", rest: "jusqu’à 18h"), "l'état du serveur, tel quel")
        precondition(!d.isStale(at: at("2026-12-28T09:01:59Z")) && d.isStale(at: at("2026-12-28T09:02:01Z")), "au-delà de deux minutes, la fiche recharge")
        precondition(d.cafe.menu?.delivery == true && d.cafe.menu?.sections?.first?.items?[1].note == "230 ml" && d.cafe.menu?.sections?.first?.items?[0].note == nil)
        precondition(Phone.label(d.cafe.links?.phone ?? "") == "+32 4 223 02 32" && Phone.label("+32470123456") == "+32 470 12 34 56" && Phone.label("04 223 02 32") == "04 223 02 32")
        let merged = c.merged(with: d.cafe)
        precondition(merged.exceptions?.first?.note == "Réveillon" && merged.week[5].text == "9h–18h" && merged.id == c.id)
        let broken = #"{"cafe":{"id":"x","slug":"x","name":"X","lat":"nord","tags":"aucun","hours":null,"menu":{"sections":[{"items":[{"name":"Espresso","price":{"eur":2}}]}]},"open":7}}"#
        let b = try JSONDecoder().decode(CafeDetail.self, from: Data(broken.utf8))
        precondition(b.cafe.lat == nil && b.cafe.tags == nil && b.cafe.open == nil && b.cafe.menu?.sections?.first?.items?.first?.name == "Espresso" && b.serverStatus == .unsure)
        precondition((try? JSONDecoder().decode(CafeDetail.self, from: Data(#"{"cafe":{"slug":"x"}}"#.utf8))) == nil, "sans identité : pas de fiche")
        precondition((try? JSONDecoder().decode(CafeDetail.self, from: Data("<!doctype html><title>503</title>".utf8))) == nil, "page HTML d'une panne : pas de détail")
        // La liste versionnée { v, cafes } se lit comme l'ancienne.
        let page = try JSONDecoder().decode(Cafes.Page.self, from: Data(#"{"v":1,"cafes":[]}"#.utf8))
        precondition(page.cafes.isEmpty)
        let ok = #"{"id":"a","status":"published","slug":"a","name":"A","address":"x","lat":50.6,"lon":5.5,"citySlug":"liege","countrySlug":"belgique"}"#
        let mixed = try JSONDecoder().decode(Cafes.Page.self, from: Data(#"{"v":1,"cafes":[\#(ok),{"id":"b","lat":"nord"},7,\#(ok)]}"#.utf8))
        precondition(mixed.cafes.count == 2, "un café mal formé est écarté, pas toute la liste")
        precondition(c.url.absoluteString == "https://wheres.coffee/fr/belgique/liege/a/")
        precondition(Opens.chip(10, saved: false) == "Ouverts maintenant · 10" && Opens.chip(0, saved: false) == "Ouverts maintenant")
        precondition(!Opens.chip(10, saved: true).contains("maintenant") && !Opens.spoken(10, saved: true).contains("10") && Opens.among(6, 5, saved: true) == "6 cafés", "horaires enregistrés : ni présent, ni compte")
        precondition(Opens.among(1, 1, saved: false) == "1 café, 1 ouvert" && Opens.among(6, 5, saved: false) == "6 cafés, 5 ouverts")
        print("guide natif : ok")
    }
}
