import CoreGraphics
import Foundation
import ImageIO

// Écrire, sans simulateur : ce qui part, ce que veut dire une réponse, et ce qu'on fait quand elle se perd.
@main struct EcrireTest {
    static func main() { verdicts(); liens(); passage(); avis(); passees(); proposer(); photo(); print("écrire : ok") }

    static func verdicts() {
        let v = { (s: Int, b: [String: Any]) in Verdict(SiteAnswer(status: s, body: b)) }
        precondition(Verdict(nil) == .lost && v(503, [:]) == .lost && v(500, [:]) == .lost, "sans réponse claire, on relit")
        precondition(v(200, ["ok": true]) == .done && v(201, ["id": "1"]) == .done && v(200, ["text": "<!doctype html>"]) == .lost, "une page n'est pas un succès")
        precondition(v(401, [:]) == .guest && v(404, ["text": "Visite introuvable"]) == .gone && v(0, [:]) == .offline && v(-1, [:]) == .cancelled)
        precondition(v(422, ["error": "date", "message": "Date pas changée."]) == .refused("Date pas changée.") && v(422, ["error": "Les liens ne sont pas acceptés."]) == .refused("Les liens ne sont pas acceptés."))
        precondition(v(422, ["text": "Note trop longue"]) == .refused("Note trop longue") && v(422, ["error": "generic"]) == .refused("Le site a refusé cet envoi.") && v(403, ["text": "<p>a b</p>"]) == .refused("Le site a refusé cet envoi."), "jamais un code ni du HTML")
        precondition(Verdict(SiteAnswer(status: 429, body: ["text": "Trop de requêtes"], retryAfter: 42)) == .refused("Trop d’envois. Réessaie dans 42\u{00A0}s."))
    }

    static func liens() {
        precondition(Writing("/fr/contribuer/?cafe=01A") == .propose(cafe: "01A", kind: nil, day: nil) && Writing("/fr/contribuer/?type=new_place") == .propose(cafe: nil, kind: "new_place", day: nil))
        precondition(Writing("/fr/contribuer/?cafe=01A&type=hours&jour=6") == .propose(cafe: "01A", kind: "hours", day: 6) && Writing("/fr/contribuer/?cafe=01A&type=new_place&jour=9") == .propose(cafe: "01A", kind: nil, day: nil))
        precondition(Writing("/fr/passport/journal/?ville=liege&passage=01V#edition") == .visit("01V") && Writing("/fr/passport/journal/") == nil && Writing("/fr/profil/contributions/") == nil)
    }

    static func facts(_ day: String?, _ status: String = "declared", drink: String? = nil, note: String? = nil, photo: Bool = false) -> VisitFacts {
        let cafe: [String: Any] = ["id": "01A", "name": "Café Exemple (Modèle)", "slug": "x", "citySlug": "liege", "countrySlug": "belgique"]
        var j: [String: Any] = ["id": "01V", "status": status, "cafe": cafe]
        j["day"] = day; j["drink"] = drink; j["note"] = note; j["photo"] = photo ? "/api/visits/01V/photo/" : nil
        return VisitFacts(Passport.Visit(j)!)
    }
    static func passage() {
        let f = facts("2026-12", drink: "Thé", note: "Au fond")
        precondition(f.drink == "the" && f.spot.name == "Café Exemple" && VisitDraft().steps(from: f).isEmpty, "rien touché, rien n'est envoyé")
        precondition(VisitDraft(day: "2026-12-04", drink: "", note: "Au fond ", photo: nil).steps(from: f) == [.date("2026-12-04"), .drink("")], "une note inchangée ne repart pas")
        precondition(VisitDraft(note: "  ").steps(from: f).isEmpty, "une note vidée ne s'efface pas, elle ne s'envoie pas")
        precondition(VisitDraft(note: "  ", photo: Data([1])).steps(from: f) == [.note("", photo: true)])
        precondition(VisitDraft(day: "2026-12-04").steps(from: facts("2026-12-01", "confirmed")).isEmpty, "la date d'un passage confirmé ne change pas")
        var d = VisitDraft(day: "2026-12-04", drink: "latte", note: "Neuf", photo: Data([1]))
        d.settle(before: f, now: facts("2026-12-04", drink: "Thé", note: "Neuf", photo: true))
        precondition(d == VisitDraft(drink: "latte"), "ce qui est arrivé ne repart pas ; le reste attend")
        d = VisitDraft(photo: Data([1])); d.settle(before: facts(nil, photo: true), now: facts(nil, photo: true))
        precondition(d.photo != nil, "une photo remplacée garde son adresse : on ne prétend pas qu'elle est arrivée")
    }

    static func avis() {
        let page = ReviewPage(["reviews": [], "mine": ["id": "01R", "body": "Très bon", "tags": ["calme"], "status": "hidden"], "form": ["canWrite": false, "max": 10, "groups": [["name": "Lieu", "tags": [["tag": "calme", "label": "Calme"]]], ["name": "Vide", "tags": []]]]])!
        precondition(page.mine!.hidden && !page.canWrite && page.groups.count == 1 && ReviewPage(["error": "x"]) == nil)
        let old = ReviewPage(["reviews": [], "mine": NSNull()])!
        precondition(old.canWrite && old.max == 280 && old.mine == nil, "un site sans `form` : c'est lui qui tranchera")
        var d = ReviewDraft()
        precondition(d.fields("01A", page.mine).map { "\($0.0)=\($0.1)" } == ["cafeId=01A", "body=Très bon", "tags=calme"], "les étiquettes déjà choisies repartent, sinon le site les enlève")
        d.body = "  Très   bien \n"; precondition(d.left(page) == 1 && d.problem(page) == nil && d.landed(in: .init(id: "01R", body: "Très bien", tags: ["calme"], hidden: false), was: page.mine) && !d.landed(in: page.mine, was: page.mine) && !d.landed(in: nil, was: nil))
        d.body = "👩‍💻👩‍💻👩‍💻"; precondition(d.left(page) == -5 && d.problem(page) == "10 caractères maximum.", "compté comme le site")
        d.body = " \n"; precondition(d.problem(page) == "Écris quelques mots, même trois.")
    }

    static func passees() {
        var p = PastDraft(picks: ["01B": "2025-03", "01A": ""], unsure: true)
        precondition(p.items == [["cafeId": "01A"], ["cafeId": "01B", "visitedOn": "2025-03"]])
        let key = p.key
        precondition(p.settle(now: ["01A", "01Z"]) == 1 && p.picks == ["01B": "2025-03"] && p.unsure && p.settle(now: ["01A"]) == 0, "ce qui est arrivé ne repart pas")
        p.unsure = false; p.picks["01B"] = "2025-03"; precondition(p.key == key, "le même envoi garde sa clé")
        p.picks["01B"] = ""; let dated = p.key; p.picks["01C"] = ""; precondition(Set([key, dated, p.key]).count == 3, "une date ou un café change : un autre envoi")
        precondition(PastDraft.months(year: 2026, today: "2026-03-09") == ["2026-01", "2026-02", "2026-03"])
    }

    static func proposer() {
        let texts = ["day.closed": "Fermé", "day.none": "Aucun horaire", "day.unknown": "Je ne sais pas", "detail": "Un détail", "yes": "Oui", "no": "Non", "address.new": "La bonne adresse", "address.moved": "Le café a déménagé ?", "closure.why": "Comment le sais-tu ?", "kind.closure": "Fermeture", "closure.permanent": "Fermé pour de bon"]
        let f = ProposalForm(["kinds": [["kind": "hours", "label": "Horaires"]], "texts": texts, "cafe": ["id": "01A", "name": "X", "status": "published", "hours": [["weekday": 0, "opens": "13:30", "closes": "18:00"], ["weekday": 0, "opens": "08:30", "closes": "12:00"]]]])!
        precondition(f.current(0) == "8\u{202F}h\u{202F}30 – 12\u{202F}h, 13\u{202F}h\u{202F}30 – 18\u{202F}h" && f.current(1) == "Fermé")
        precondition(Proposal.slots([("18:00", "02:00")]) && Proposal.slots([("18:00", "02:00"), ("08:00", "12:00")]) && Proposal.slots([("08:00", "12:00"), ("12:00", "14:00")]))
        precondition(!Proposal.slots([]) && !Proposal.slots([("08:00", "08:00")]) && !Proposal.slots([("08:00", "")]) && !Proposal.slots([("08:00", "13:00"), ("12:00", "14:00")]) && !Proposal.slots([("08:00", "02:00"), ("12:00", "14:00")]))
        var p = Proposal(kind: "hours", key: "CLE")
        precondition(p.problem(today: "2026-12-28") == "err.day")
        p.toggle(0, f); precondition(p["j0"].isEmpty && p["j0-o2"] == "13:30" && p.problem(today: "2026-12-28") == "err.hours", "rien de présélectionné : ouvert ou fermé se dit")
        p["j0"] = "open"; p.toggle(1, f); p["j1"] = "unknown"
        precondition(p.problem(today: "2026-12-28") == nil && p.recap(f).map(\.label) == ["Lundi", "Mardi"] && p.recap(f)[1].value == "Je ne sais pas")
        let sent = p.fields(cafe: "01A").map { "\($0.0)=\($0.1)" }
        precondition(sent.filter { $0.hasPrefix("jour=") } == ["jour=0", "jour=1"] && sent.contains("cle=CLE") && sent.contains("j0-deux=oui") && sent.contains("j0-c2=18:00") && !sent.contains("autre=oui"))
        p["j0"] = "closed"; precondition(!p.fields(cafe: "01A").contains { $0.0 == "j0-o1" }, "ce qu'on a écarté ne part pas")
        var c = Proposal(kind: "closure"); c["etat"] = "permanent"
        precondition(c.problem(today: "2026-12-28") == "err.reason"); c["texte"] = "Une affiche"; c["du"] = "2026-01-01"
        precondition(c.problem(today: "2026-12-28") == nil && !c.fields(cafe: "01A").contains { $0.0 == "du" } && c.recap(f).count == 2)
        c["etat"] = "temporary"; c["au"] = "2025-12-31"; precondition(c.problem(today: "2026-12-28") == "err.date")
        var e = Proposal(kind: "exception"); e["date"] = "2027-12-28"; e["etat"] = "closed"
        precondition(e.problem(today: "2026-12-28") == nil); e["date"] = "2027-12-29"; precondition(e.problem(today: "2026-12-28") == "err.date"); e["date"] = "2026-12-27"; precondition(e.problem(today: "2026-12-28") == "err.date")
        var n = Proposal(kind: "new_place"); n["nom"] = "Brûlerie"; n["ville"] = "Liège"
        precondition(n.problem(today: "") == "err.where"); n["lien"] = "javascript:x"; precondition(n.problem(today: "") == "err.link"); n["lien"] = "https://exemple"; precondition(n.problem(today: "") == "err.link"); n["lien"] = "https://exemple.test/x"
        precondition(n.problem(today: "") == nil && !n.fields(cafe: nil).contains { $0.0 == "cafeId" })
        n.distinct = true; precondition(n.fields(cafe: nil).contains { $0 == ("autre", "oui") })
        var g = Proposal(kind: "photo"); g["usage"] = "gallery"; precondition(g.problem(today: "") == "err.photo_missing"); g.photo = Data([1])
        precondition(g.problem(today: "") == "err.rights"); for k in ["droits", "publication", "personnes"] { g[k] = "oui" }
        precondition(g.problem(today: "") == "err.credit"); g["credit"] = "Essai"; precondition(g.problem(today: "") == nil)
        g["usage"] = "proof"; precondition(!g.fields(cafe: "01A").contains { $0.0 == "droits" || $0.0 == "credit" }, "aucun accord ne part pour un justificatif")
        precondition(Lookalike.list(["matches": [["id": "1", "name": "A", "href": "/fr/x/"], ["id": "2"]]]).count == 1 && Proposal().key != Proposal().key)
        // Un lien vers un sujet, un jour : il l'emporte sur le brouillon, sans rien en perdre.
        let page = ProposalForm(["kinds": [["kind": "hours"]], "texts": [String: String]()])!
        var l = Proposal(kind: "other"); l["texte"] = "Déjà écrit"; l.ready = true
        l.aim("hours", day: 2, page); precondition(l.kind == "hours" && l.days == [2] && l["texte"] == "Déjà écrit" && !l.ready)
        l.ready = true; l.aim("hours", day: 2, page); precondition(l.days == [2] && l.ready, "déjà ce sujet et ce jour : rien ne bouge")
        l.unsure = true; l.aim("closure", day: nil, page); precondition(l.kind == "hours", "partie sans réponse : elle ne change plus")
        var h = Proposal(kind: "new_place"); h["nom"] = "Brûlerie"; h.distinct = true
        h["ville"] = "Liège"; h["nom"] = "Brûlerie"; precondition(h.distinct); h["nom"] = "Torréfaction"; precondition(!h.distinct, "un autre nom peut ressembler à un autre café")
    }

    static func photo() {
        // 2000 × 1000, tournée d'un quart (orientation 6), avec position et appareil.
        let c = CGContext(data: nil, width: 2000, height: 1000, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1000, height: 1000)) // la moitié droite reste transparente
        let raw = NSMutableData(), d = CGImageDestinationCreateWithData(raw, "public.tiff" as CFString, 1, nil)!
        CGImageDestinationAddImage(d, c.makeImage()!, [kCGImagePropertyOrientation: 6, kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 50.6, kCGImagePropertyGPSLatitudeRef: "N"], kCGImagePropertyExifDictionary: [kCGImagePropertyExifUserComment: "SECRET"]] as [CFString: Any] as CFDictionary)
        precondition(CGImageDestinationFinalize(d))
        var asked = Proposal(kind: "photo"); let before = asked.written
        asked.ready = true; precondition(asked.written == before, "relire n'est pas changer")
        asked.photo = Data([1]); precondition(asked.written != before); asked.photo = nil; asked.kind = "hours"; precondition(asked.written != before, "la photo ou le sujet change : l'erreur d'avant ne vaut plus")
        let props = { (x: Data) in CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithData(x as CFData, nil)!, 0, nil) as! [CFString: Any] }
        precondition(props(raw as Data)[kCGImagePropertyGPSDictionary] != nil, "l'original porte bien une position")
        let out = PhotoPrep.jpeg(raw as Data)!, p = props(out)
        precondition(p[kCGImagePropertyPixelWidth] as? Int == 800 && p[kCGImagePropertyPixelHeight] as? Int == 1600, "1 600 px au plus, à l'endroit : \(p[kCGImagePropertyPixelWidth] ?? 0) × \(p[kCGImagePropertyPixelHeight] ?? 0)")
        precondition(p[kCGImagePropertyGPSDictionary] == nil && (p[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifUserComment] == nil && (p[kCGImagePropertyOrientation] as? Int ?? 1) == 1, "ni position ni réglages")
        precondition(out.starts(with: [0xFF, 0xD8]) && PhotoPrep.jpeg(Data("pas une image".utf8)) == nil)
        let small = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithData(out as CFData, nil)!, 0, nil)!, px = CGContext(data: nil, width: 800, height: 1600, bitsPerComponent: 8, bytesPerRow: 3200, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        px.draw(small, in: CGRect(x: 0, y: 0, width: 800, height: 1600))
        let b = px.data!.assumingMemoryBound(to: UInt8.self), low = (1500 * 800 + 400) * 4
        precondition(b[low] > 240 && b[low + 1] > 240 && b[low + 2] > 240, "le transparent devient blanc, pas noir")
    }
}
