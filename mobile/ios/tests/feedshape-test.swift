import Foundation

// La mise en page des cafés : personne de perdu ni de doublé, l'ordre gardé, des cadres et des largeurs bornés.

@main enum FeedShapeTest {
    static func cafe(_ n: Int, photo: Bool = true) -> Cafe {
        let image = photo ? #","photo":{"url":"/media/cafes/\#(n)/1.webp"}"# : ""
        let json = #"{"id":"c\#(n)","status":"published","slug":"cafe-\#(n)","name":"Café \#(n)","address":"Rue \#(n)","lat":50.6,"lon":5.5,"citySlug":"liege","countrySlug":"belgique"\#(image)}"#
        return try! JSONDecoder().decode(Cafe.self, from: Data(json.utf8))
    }

    static func main() {
        let shapes: [[CGFloat]] = [[0.75], [1.5], [0.75, 1.5], [1.5, 0.75, 0.75], [0.8, 0.8, 1.34, 1.34, 1.34]]
        for shape in shapes {
            for count in 0...12 {
                let cafes = (0..<count).map { cafe($0) }, ratio = { (c: Cafe) -> CGFloat in shape[Int(c.id.dropFirst())! % shape.count] }
                for cover in [true, false] {
                    for right in [true, false] {
                        let pages = FeedShape.pages(cafes, cover: cover, right: right, ratio: ratio)
                        precondition(pages.flatMap(\.cafes).map(\.id) == cafes.map(\.id), "personne de perdu, l'ordre gardé")
                        precondition(pages.allSatisfy { (1...2).contains($0.cafes.count) }, "deux par gabarit au plus")
                        precondition(Set(pages.map(\.id)).count == pages.count, "un repère par gabarit")
                        precondition(pages.enumerated().allSatisfy { $1.right == (right != ($0 % 2 == 1)) }, "le poids change de bord à chaque gabarit")
                        var before = false
                        for (n, page) in pages.enumerated() {
                            var lying = false
                            switch page.block {
                            case .cover: precondition(cover && n == 0)
                            case .solo: precondition(n == pages.count - 1, "un café seul ne vient qu'à la fin")
                            case .landscape: lying = true; precondition(!before || n == pages.count - 1, "pas de pile de photos couchées")
                            case .duo(_, _, let bigFirst): precondition(bigFirst != page.right)
                            }
                            before = lying
                            for width: CGFloat in [320, 375, 393, 430] {
                                let pieces = FeedShape.pieces(page, width: width)
                                precondition(pieces.count == page.cafes.count && pieces.map(\.share).reduce(0, +) < 0.98, "rien ne se chevauche")
                                precondition(pieces.allSatisfy { $0.share * width >= 0.3 * width - 0.01 && $0.drop >= 0 }, "le petit fait 30 % de l'écran au moins")
                                precondition(pieces.count < 2 || pieces[0].right != pieces[1].right)
                            }
                        }
                    }
                }
            }
        }

        // La couverture prend le suivant en petit ; seule, elle est plus grande.
        let two = FeedShape.pages([cafe(1), cafe(2)], ratio: { _ in 0.8 })
        precondition(two.count == 1 && FeedShape.pieces(two[0], width: 393).map(\.share) == [0.575, 0.4] && FeedShape.pieces(two[0], width: 393)[1].drop == 56)
        precondition(FeedShape.pieces(FeedShape.pages([cafe(1)], ratio: { _ in 0.8 })[0], width: 393).map(\.share) == [0.763])
        precondition(FeedShape.blocks([cafe(1), cafe(2), cafe(3)], ratio: { _ in 0.8 }).count == 2)

        // Le cadre, toujours borné.
        for place in [FeedShape.Place.cover, .wide, .pair] {
            for ratio: CGFloat in [-1, 0, .nan, .infinity, 0.1, 0.56, 0.75, 1, 1.34, 3] {
                let framed = FeedShape.frame(ratio, in: place)
                precondition(framed >= 0.72 && framed <= 1.34)
            }
        }
        precondition(FeedShape.frame(3, in: .pair) == 1.05 && FeedShape.frame(3, in: .cover) == 1.2 && FeedShape.frame(.nan, in: .wide) == 0.8)

        // La découpe : stable, et les trois servent.
        precondition(FeedShape.cut("grain-liege") == FeedShape.cut("grain-liege") && (0..<30).allSatisfy { (0..<3).contains(FeedShape.cut("cafe-\($0)")) })
        precondition(Set((0..<30).map { FeedShape.cut("cafe-\($0)") }).count == 3)

        // La sélection : avec photo d'abord, paire, huit au plus.
        for count in 0...14 {
            let cafes = (0..<count).map { cafe($0, photo: $0 % 3 != 0) }, picks = FeedShape.picks(cafes)
            precondition(picks.count <= 8 && picks.count % 2 == 0 && picks.count >= min(8, count - 1) && Set(picks.map(\.id)).count == picks.count)
            let bare = picks.firstIndex { $0.photo == nil } ?? picks.count
            precondition(picks[bare...].allSatisfy { $0.photo == nil }, "sans photo : à la fin")
        }

        // Du neuf d'abord, puis ce qui reste à découvrir. `new` vient du serveur ; `unvisited`, du journal du membre.
        func fresh(_ n: Int, new: Bool = false, unvisited: Bool? = nil, photo: Bool = true) -> Cafe {
            let image = photo ? #","photo":{"url":"/media/cafes/\#(n)/1.webp"}"# : ""
            let json = #"{"id":"c\#(n)","status":"published","slug":"cafe-\#(n)","name":"Café \#(n)","address":"Rue \#(n)","lat":50.6,"lon":5.5,"citySlug":"liege","countrySlug":"belgique","badges":[\#(new ? #""popular","new""# : #""institution""#)]\#(image)}"#
            var c = try! JSONDecoder().decode(Cafe.self, from: Data(json.utf8)); c.unvisited = unvisited; return c
        }
        func ids(_ cafes: [Cafe]) -> [String] { FeedShape.picks(cafes).map(\.id) }
        let plain = (0..<10).map { fresh($0) }
        precondition(ids(plain) == (0..<8).map { "c\($0)" }, "rien de neuf, journal pas lu : l'ordre reçu")
        precondition(ids((0..<10).map { fresh($0, unvisited: false) }) == (0..<8).map { "c\($0)" }, "tout visité : l'ordre reçu")
        precondition(ids((0..<10).map { fresh($0, unvisited: true) }) == (0..<8).map { "c\($0)" }, "rien de visité : l'ordre reçu")
        // Invité : seules les nouveautés remontent, dans leur ordre.
        precondition(ids((0..<10).map { fresh($0, new: $0 == 9 || $0 == 4) }) == ["c4", "c9", "c0", "c1", "c2", "c3", "c5", "c6"])
        // Membre : le neuf, puis le pas encore visité, puis le reste. Un café neuf déjà à son journal n'est plus à découvrir.
        let member = (0..<10).map { fresh($0, new: $0 == 9 || $0 == 0, unvisited: $0 % 2 == 1 ? true : false) }
        precondition(ids(member) == ["c9", "c1", "c3", "c5", "c7", "c0", "c2", "c4"])
        // La photo garde le premier mot : un café neuf sans photo ne fait pas la couverture.
        precondition(ids((0..<10).map { fresh($0, new: $0 == 5, photo: $0 != 5) }).first == "c0")
        precondition(ids((0..<4).map { fresh($0, new: $0 == 3, photo: $0 != 3) }) == ["c0", "c1", "c2", "c3"])

        // La une : la première adresse à découvrir qui est ouverte passe devant, les autres gardent leur ordre ; personne de perdu.
        func front(_ cafes: [Cafe], open: Set<String>) -> [String] { FeedShape.front(cafes, left: { open.contains($0.id) ? 300 : nil }).map(\.id) }
        let eight = (0..<8).map { fresh($0, unvisited: true) }
        precondition(front(eight, open: []) == eight.map(\.id), "tout est fermé : l'ordre de la sélection")
        precondition(front(eight, open: ["c0", "c5"]) == eight.map(\.id), "la première est ouverte : rien ne bouge")
        precondition(front(eight, open: ["c3", "c5"]) == ["c3", "c0", "c1", "c2", "c4", "c5", "c6", "c7"])
        precondition(front((0..<8).map { fresh($0) }, open: ["c2"]).first == "c2", "journal pas lu : un café ouvert suffit")
        // Déjà au journal, ou sans photo : jamais à la une pour cette raison.
        let mixed = (0..<8).map { fresh($0, unvisited: $0 != 2, photo: $0 != 4) }
        precondition(front(mixed, open: ["c2", "c4", "c6"]) == ["c6", "c0", "c1", "c2", "c3", "c4", "c5", "c7"])
        precondition(front(mixed, open: ["c2", "c4"]) == mixed.map(\.id))
        precondition(front([], open: ["c0"]).isEmpty)
        for count in 0...9 {
            let cafes = (0..<count).map { fresh($0, unvisited: $0 % 2 == 0) }
            precondition(Set(front(cafes, open: ["c4", "c6"])) == Set(cafes.map(\.id)) && front(cafes, open: ["c4", "c6"]).count == count)
        }
        // Un café qui ferme avant qu'on y soit ne prend pas la une si un autre reste ouvert assez longtemps. Il garde son rang dans la sélection.
        func lead(_ cafes: [Cafe], left: [String: Int], meters: [String: Double] = [:]) -> [String] {
            FeedShape.front(cafes, left: { left[$0.id] }, meters: { meters[$0.id] }).map(\.id)
        }
        precondition(lead(eight, left: ["c0": 6, "c3": 240]) == ["c3", "c0", "c1", "c2", "c4", "c5", "c6", "c7"], "« ferme dans 6 min » cède la une, et reste deuxième")
        precondition(lead(eight, left: ["c0": 6, "c3": 10, "c5": 240]) == ["c5", "c0", "c1", "c2", "c3", "c4", "c6", "c7"])
        precondition(lead(eight, left: ["c0": 240, "c3": 6]) == eight.map(\.id), "la première tient : rien ne bouge")
        precondition(lead(eight, left: ["c0": 6]) == eight.map(\.id) && lead(eight, left: ["c2": 6, "c5": 4]).first == "c2" && lead(eight, left: ["c0": 6, "c5": 30]).first == "c5" && lead(eight, left: ["c2": 6, "c5": 6]).first == "c2", "personne ne tient : celui qui reste ouvert le plus longtemps, le premier à égalité")
        precondition(lead(mixed, left: ["c0": 6, "c2": 240, "c4": 240]) == mixed.map(\.id), "déjà au journal, ou sans photo : ne prend pas la une pour autant")
        // « Assez longtemps » : le trajet à pied (80 m par minute, 45 min au plus) et vingt minutes sur place ; sans distance, 45 min.
        precondition(FeedShape.needed(meters: nil) == 45 && FeedShape.needed(meters: 0) == 20 && FeedShape.needed(meters: 800) == 30 && FeedShape.needed(meters: 810) == 31)
        precondition(FeedShape.needed(meters: 9000) == 65 && FeedShape.needed(meters: .nan) == 45 && FeedShape.needed(meters: -5) == 45)
        precondition(FeedShape.reachable(left: 30, meters: 800) && !FeedShape.reachable(left: 29, meters: 800) && !FeedShape.reachable(left: 44, meters: nil) && FeedShape.reachable(left: 45, meters: nil))
        // À deux pas, 25 min suffisent ; à 2 km, non : un voisin ouvert plus longtemps passe devant. Sans position, le seuil fixe.
        precondition(lead(eight, left: ["c0": 25, "c3": 240], meters: ["c0": 150, "c3": 400]) == eight.map(\.id))
        precondition(lead(eight, left: ["c0": 25, "c3": 240], meters: ["c0": 2000, "c3": 400]).first == "c3")
        precondition(lead(eight, left: ["c0": 25, "c3": 240]).first == "c3" && lead(eight, left: ["c0": 45, "c3": 240]).first == "c0")
        precondition(lead(eight, left: ["c0": 240, "c3": 240], meters: ["c0": 3000, "c3": 100]) == eight.map(\.id), "la distance ne trie pas : elle écarte seulement ce qu'on n'atteint pas")
        for count in 0...9 { // personne de perdu, personne de doublé, et les autres dans leur ordre
            let cafes = (0..<count).map { fresh($0, unvisited: $0 % 2 == 0) }, out = lead(cafes, left: ["c0": 3, "c2": 9, "c4": 200, "c6": 200], meters: ["c4": 100])
            precondition(out.sorted() == cafes.map(\.id).sorted() && Array(out.dropFirst()) == cafes.map(\.id).filter { $0 != out.first })
        }
        // Une seule mention à la une : l'étiquette de la photo d'abord, « pas encore visité » sinon, et rien sans journal lu.
        precondition(!FeedShape.unvisitedNote(fresh(0, new: true, unvisited: true), marked: true), "« Nouveau ! » suffit")
        precondition(FeedShape.unvisitedNote(fresh(0, unvisited: true), marked: false), "sans étiquette : « pas encore visité »")
        precondition(!FeedShape.unvisitedNote(fresh(0, unvisited: false), marked: false) && !FeedShape.unvisitedNote(fresh(0), marked: false), "visité, ou journal pas lu : rien")
        // Sa photo : plus d'un tiers de l'écran, et la place d'un nom à côté, même sur un écran court.
        for short in [true, false] { precondition((0.4...0.56).contains(FeedShape.lead(short: short))) }
        precondition(FeedShape.lead(short: true) < FeedShape.lead(short: false))
        // La paire d'ouverture : sa hauteur suit l'écran. À 393 × 852, elle finit au-dessus du tampon ; jamais plus de 0,84 de la largeur, jamais moins de la moitié.
        let usual = CGSize(width: 393, height: 852)
        precondition(FeedShape.coverHead + FeedShape.coverTall(screen: usual) * usual.width <= usual.height - FeedShape.coverFoot + 0.5, "nom, état et distance au-dessus de la barre")
        precondition(FeedShape.coverTall(screen: CGSize(width: 440, height: 956)) == 0.84 && FeedShape.coverTall(screen: CGSize(width: 375, height: 667)) == 0.5)
        precondition(FeedShape.coverTall(screen: .zero) == 0.84)
        for size in [CGSize(width: 320, height: 568), usual, CGSize(width: 402, height: 874), CGSize(width: 430, height: 932)] { precondition((0.5...0.84).contains(FeedShape.coverTall(screen: size))) }
        print("feedshape : ok")
    }
}
