// Moi : lectures privées, phrases et bascules, sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Feed,Me}.swift ios/tests/me-test.swift -o /tmp/me && /tmp/me
import Foundation

@main struct Check {
    static func json(_ s: String) -> [String: Any] { try! JSONSerialization.jsonObject(with: Data(s.utf8)) as! [String: Any] }
    static func read<T: Decodable>(_ type: T.Type, _ s: String) -> T { guard case .data(let d) = MeAnswer<T>((200, json(s))) else { fatalError("illisible : \(type)") }; return d }

    static func main() {
        lectures(); contributions(); amis(); visiter()
        print("Moi : ok")
    }

    /// Les exemples de docs/api-mobile.md, avec les champs `null`.
    static func lectures() {
        let me = read(Me.self, #"{"signedIn":true,"name":"@lea-cafe","initial":"L","image":null,"woffees":370,"profileUrl":null,"manager":false,"admin":false,"counts":{"passages":36,"cafes":12,"stickers":9,"toVisit":4,"friendRequests":1,"gestion":0}}"#)
        precondition(me.counts.friendRequests == 1 && me.profileUrl == nil && !me.admin)
        let r = read(Reglages.self, #"{"signedIn":true,"email":"lea@example.test","handle":null,"publicName":null,"lang":"fr","profileUrl":null,"profilePublic":true,"rankingOptIn":true,"friendsHideVisits":false,"emailRecap":true,"visitQuestions":true,"device":{"dhab":true,"dhabSince":null,"manies":true,"pres":true},"blocked":[{"id":"01MEMBRE","name":"Membre","since":"2026-12-01"}]}"#)
        precondition(r.handle == nil && r.blocked.count == 1)
        precondition(!Mirror(reflecting: r).children.contains { $0.label == "email" }, "l'adresse e-mail n'est pas gardée")
        let f = read(Friends.self, #"{"signedIn":true,"handle":"lea-cafe","shareUrl":null,"hidesVisits":true,"sees":"x","incoming":[{"id":"1","name":"max","url":null}],"outgoing":[],"friends":[{"id":"2","name":"noe","url":null,"cafes":null,"last":[]}],"board":[]}"#)
        precondition(f.friends[0].cafes == nil && f.incoming[0].name == "max")
        // Seul un 200 qui le dit vaut déconnexion.
        func kind(_ a: (Int, [String: Any])?) -> String { switch MeAnswer<Me>(a.map { (status: $0.0, body: $0.1) }) { case .silent: "silence"; case .failed: "panne"; case .guest: "invité"; case .data: "membre" } }
        precondition(kind(nil) == "silence" && kind((503, ["error": "indisponible"])) == "panne" && kind((503, ["signedIn": false])) == "panne" && kind((200, [:])) == "panne")
        precondition(kind((200, ["signedIn": false])) == "invité" && kind((200, ["signedIn": true])) == "panne", "une réponse incomplète est une panne")
        precondition(Releve.said(1) == "1 woffee" && Releve.said(370) == "370 woffees" && Releve.said(89925).filter(\.isNumber) == "89925" && Releve.said(89925) != "89925 woffees" && Releve.signed(-130) == "\u{2212}\u{202F}130" && Releve.signed(30) == "+\u{202F}30")
    }

    static func contributions() {
        func one(_ id: String, _ day: String, _ status: String, said: Bool) -> String { #"{"id":"\#(id)","day":"\#(day)","name":"\#(id)","url":null,"kind":"new_place","kindLabel":"Nouveau café","status":"\#(status)","statusLabel":"x","message":\#(said ? #"{"title":"Merci.","body":"En ligne."}"# : "null"),"canWithdraw":\#(status == "pending")}"# }
        func all(_ list: [String]) -> Contributions { read(Contributions.self, #"{"signedIn":true,"contributions":[\#(list.joined(separator: ","))]}"#) }
        let now = Heure.date("2026-12-28")!
        let c = all([one("a", "2026-12-27", "pending", said: false), one("b", "2026-12-20", "accepted", said: true), one("c", "2026-10-01", "refused", said: true)])
        precondition(c.groups.map(\.title) == ["En attente", "Validées", "Refermées"] && all([one("w", "2026-12-27", "withdrawn", said: false)]).groups.map(\.title) == ["Refermées"], "rien ne se perd, aucun titre vide")
        precondition(c.news(now: now)?.id == "b" && c.detail == "1 en attente, 2 traitées")
        precondition(all([one("c", "2026-12-01", "refused", said: true)]).news(now: now) == nil, "trop ancienne pour qu'on sache quand la réponse est venue")
        precondition(all([one("p", "2026-12-27", "pending", said: false), one("r", "2026-12-27", "review", said: false), one("b", "2026-12-20", "accepted", said: true), one("c", "2026-10-01", "refused", said: true)]).contributions.map(\.saysStatus) == [false, true, false, true], "« À vérifier » se distingue de « En attente »")
        precondition(all([]).detail == nil && all([one("w", "2026-12-27", "withdrawn", said: false)]).detail == nil)
    }

    static func amis() {
        func said(_ status: Int, _ s: String) -> (ok: Bool, text: String) { FriendAct.said((status, json(s)), name: "max") }
        precondition(said(200, #"{"ok":"envoyee","id":"1"}"#) == (true, "Demande envoyée à max. Si ce pseudo existe, sa réponse arrive ici."), "on ne dit jamais si le pseudo existe")
        precondition(said(200, #"{"ok":"amis"}"#).ok && said(422, #"{"error":"toi","message":"C’est ton propre pseudo."}"#) == (false, "C’est ton propre pseudo."))
        precondition(!said(503, "{}").ok && !said(200, "{}").ok && !FriendAct.said(nil, name: "max").ok, "une réponse perdue n'est jamais un succès")
    }

    static func visiter() {
        func cafe(_ id: String, _ opens: String) -> Cafe { try! JSONDecoder().decode(Cafe.self, from: Data(#"{"id":"\#(id)","status":"published","slug":"\#(id)","name":"\#(id)","address":"x","lat":50.6,"lon":5.5,"citySlug":"liege","cityName":"Liège","countrySlug":"belgique","quartier":"Témoin","hours":[\#((0..<7).map { #"{"weekday":\#($0),"opens":"\#(opens)","closes":"18:00"}"# }.joined(separator: ","))]}"#.utf8)) }
        func item(_ id: String) -> String { #"{"id":"\#(id)","slug":"\#(id)","name":"\#(id)","citySlug":"liege","cityName":"Liège","countrySlug":"belgique","address":"x","cafeStatus":"published","status":"saved"}"# }
        let f = read(Favoris.self, #"{"signedIn":true,"toVisit":[\#(["parti", "tard", "ouvert"].map(item).joined(separator: ","))],"visited":[]}"#)
        let rows = f.rows([cafe("ailleurs", "08:00"), cafe("tard", "14:00"), cafe("ouvert", "08:00")], now: ISO8601DateFormatter().date(from: "2026-12-21T11:00:00Z")!, meters: { _ in nil })
        precondition(rows.map(\.id) == ["ouvert", "tard", "parti"] && rows[2].cafe == nil, "ouverts d'abord, hors du guide à la fin, jamais un café non gardé")
        precondition(Bascule.next(wanted: false, status: 200, favorite: false, tries: 1) == .done)
        precondition(Bascule.next(wanted: false, status: 200, favorite: true, tries: 1) == .again && Bascule.next(wanted: false, status: 200, favorite: true, tries: 2) == .unknown, "déjà retiré ailleurs : une bascule de plus, pas trois")
        precondition(Bascule.next(wanted: false, status: nil, favorite: nil, tries: 1) == .unknown && Bascule.next(wanted: false, status: 503, favorite: nil, tries: 1) == .unknown, "l'écriture a pu avoir lieu")
        precondition(Bascule.next(wanted: true, status: 401, favorite: nil, tries: 1) == .signIn && Bascule.next(wanted: true, status: 404, favorite: nil, tries: 1) == .failed)
    }
}
