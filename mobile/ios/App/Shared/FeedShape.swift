import Foundation

/// La mise en page des cafés, sans interface : qui va avec qui, de quel côté, dans quel cadre. L'ordre reçu ne change jamais, VoiceOver le suit.
/// Le rythme d'un magazine : une couverture et son petit voisin, une photo couchée, des duos inégaux, un dernier café seul de l'autre côté.
enum FeedShape {
    enum Block {
        /// Le premier café d'un quartier, et le suivant en petit s'il y en a un.
        case cover([Cafe])
        /// Une photo couchée, presque toute la largeur.
        case landscape(Cafe)
        /// Deux cafés de taille inégale. `bigFirst` : le grand est à gauche.
        case duo(Cafe, Cafe, bigFirst: Bool)
        /// Il en reste un.
        case solo(Cafe)

        var cafes: [Cafe] {
            switch self {
            case .cover(let all): all
            case .landscape(let cafe), .solo(let cafe): [cafe]
            case .duo(let a, let b, _): [a, b]
            }
        }
    }

    /// Un gabarit posé : `right`, sa pièce la plus lourde est au bord droit. D'un gabarit au suivant, elle change de bord.
    struct Page {
        let block: Block, right: Bool
        var cafes: [Cafe] { block.cafes }
        /// Le café qui ouvre le gabarit : son repère dans la liste.
        var id: String { cafes.first?.id ?? "" }
    }

    /// À partir de là, une photo est couchée et prend sa ligne.
    static let lying: CGFloat = 1.1

    /// `ratio` : le format de la photo d'un café, ou son cadre par défaut. `cover` : la suite s'ouvre sur une couverture ; `right` : elle est à droite.
    static func pages(_ cafes: [Cafe], cover: Bool = true, right: Bool = false, ratio: (Cafe) -> CGFloat) -> [Page] {
        var out: [Page] = [], side = right, i = 0
        func put(_ block: Block) { out.append(Page(block: block, right: side)); side.toggle(); i += block.cafes.count }
        if cover, !cafes.isEmpty { put(.cover(Array(cafes.prefix(2)))) }
        while i < cafes.count {
            let cafe = cafes[i], next = i + 1 < cafes.count ? cafes[i + 1] : nil
            if ratio(cafe) >= lying, next == nil || !lay(out.last) { put(.landscape(cafe)) } // deux photos couchées de suite feraient une pile
            else if let next { put(.duo(cafe, next, bigFirst: !side)) } else { put(.solo(cafe)) }
        }
        return out
    }
    private static func lay(_ page: Page?) -> Bool { if case .landscape = page?.block { return true } else { return false } }

    static func blocks(_ cafes: [Cafe], ratio: (Cafe) -> CGFloat) -> [Block] { pages(cafes, ratio: ratio).map(\.block) }

    /// Laquelle des trois découpes : la somme des caractères, comme le site. Un café garde la sienne d'un lancement à l'autre.
    static func cut(_ slug: String) -> Int { slug.utf16.reduce(0) { $0 + Int($1) } % 3 }

    /// Le cadre d'une photo dans un gabarit. Une couverture trop plate laisserait son texte à cheval sur la fin de l'aplat ; un duo, deux hauteurs sans rapport.
    enum Place { case cover, wide, pair }
    static func frame(_ ratio: CGFloat, in place: Place) -> CGFloat {
        let known = ratio.isFinite && ratio > 0 ? ratio : 0.8
        let most: CGFloat = switch place { case .cover: 1.2; case .wide: 1.34; case .pair: 1.05 }
        return min(max(known, 0.72), most)
    }

    /// La part de l'écran que prend chaque pièce, de gauche à droite pour un duo, et ce dont elle descend. Un écran de 320 resserre l'écart d'un duo.
    struct Piece: Equatable { let share: CGFloat, right: Bool, drop: CGFloat }
    /// La couverture d'un quartier et le café suivant : le second prend 40 % de la largeur, assez pour sa photo, son étiquette et un nom lisible
    /// à côté du premier, et commence un peu plus bas, sur l'aplat.
    static let coverLead: CGFloat = 0.575, coverNeighbour: CGFloat = 0.4, coverDrop: CGFloat = 56
    /// La hauteur de la paire d'ouverture, texte compris (nom, état, quartier et distance), en part de la largeur de l'écran. Jamais plus de 0,84 ;
    /// moins quand l'écran n'a pas cette place entre la tête du catalogue (titre, recherche, filtres, en-tête du quartier : 449 pt depuis le haut,
    /// zone sûre comprise) et le sommet du tampon de la barre (95 pt depuis le bas, avec un peu d'air). Le cadre de la photo, lui, ne s'aplatit jamais
    /// au-delà de 1,05 (`PieceFit`) : sur un écran de 667 pt de haut, la paire dépasse et la page défile.
    static let coverHead: CGFloat = 449, coverFoot: CGFloat = 95
    static func coverTall(screen: CGSize) -> CGFloat {
        guard screen.width > 0 else { return 0.84 }
        return min(0.84, max(0.5, (screen.height - coverHead - coverFoot) / screen.width))
    }
    static func pieces(_ page: Page, width: CGFloat) -> [Piece] {
        switch page.block {
        case .cover(let all):
            if all.count < 2 { return [Piece(share: 0.763, right: page.right, drop: 0)] }
            return [Piece(share: coverLead, right: page.right, drop: 0), Piece(share: coverNeighbour, right: !page.right, drop: coverDrop)]
        case .landscape: return [Piece(share: 0.766, right: page.right, drop: 0)]
        case .solo: return [Piece(share: 0.6, right: page.right, drop: 0)]
        case .duo(let a, _, let bigFirst):
            let tight = width < 340, big: CGFloat = tight ? 0.5 : 0.535, small: CGFloat = tight ? 0.46 : 0.425
            let second = CGFloat([22, 48, 34][cut(a.slug)]) // jamais la même marche d'un duo à l'autre
            return [Piece(share: bigFirst ? big : small, right: false, drop: bigFirst ? 0 : second), Piece(share: bigFirst ? small : big, right: true, drop: bigFirst ? second : 0)]
        }
    }

    /// La sélection « À découvrir » : ceux qui ont une photo d'abord, huit au plus, un nombre pair, comme le site (homePicks).
    /// L'app s'en écarte sur un point : parmi eux, les nouveautés du guide passent devant, puis les cafés où ce membre n'est pas encore passé.
    /// « Nouveau » est la distinction `new` du serveur (une date de publication, 60 jours : src/domain/cafe-badges.ts), jamais une date lue ici.
    /// Un invité, ou un journal pas encore lu (`unvisited` nil) : seules les nouveautés remontent. Rien de neuf et tout visité : l'ordre reçu.
    static func picks(_ cafes: [Cafe]) -> [Cafe] {
        func rank(_ cafe: Cafe) -> Int {
            if cafe.unvisited == false { return 2 } // déjà à son journal : plus rien à découvrir, même tout neuf
            return cafe.badges?.contains("new") == true ? 0 : cafe.unvisited == true ? 1 : 2
        }
        let ranked = (0...2).flatMap { r in cafes.filter { rank($0) == r } } // l'ordre reçu reste celui de chaque rang
        let shown = ranked.filter { $0.photo != nil } + ranked.filter { $0.photo == nil }, n = min(8, shown.count)
        return Array(shown.prefix(n - n % 2))
    }

    /// La une de l'Accueil : dans la sélection, la première adresse à découvrir où l'on peut entrer maintenant, et encore en arrivant, passe devant.
    /// Les autres gardent leur ordre. Elle a une photo et n'est pas déjà au journal du membre.
    /// Un café qui ferme avant qu'on y soit (`reachable`) ne prend pas la une tant qu'un autre candidat reste ouvert assez longtemps : il reste dans
    /// la sélection, à son rang. Si aucun ne tient, celui qui reste ouvert le plus longtemps passe devant. Tout est fermé,
    /// ou la première tient : rien ne bouge.
    /// `left` : les minutes avant la fermeture (`Cafe.closesIn`), nil s'il n'est pas ouvert ; `meters` : la distance, nil si on ne la connaît pas.
    /// Lus à l'instant du rangement ; l'appelant garde ensuite l'ordre, une heure qui passe ne change pas la une sous les yeux.
    static func front(_ picks: [Cafe], left: (Cafe) -> Int?, meters: (Cafe) -> Double? = { _ in nil }) -> [Cafe] {
        let open = picks.indices.filter { picks[$0].photo != nil && picks[$0].unvisited != false && left(picks[$0]) != nil }
        let lasting = open.first { n in left(picks[n]).map { reachable(left: $0, meters: meters(picks[n])) } ?? false }
        // Aucun ne tient : celui qui reste ouvert le plus longtemps, plutôt que le premier venu qui ferme dans six minutes.
        let latest = open.max { (left(picks[$0]) ?? 0, -$0) < (left(picks[$1]) ?? 0, -$1) }
        guard let n = lasting ?? latest, n > 0 else { return picks }
        var out = picks
        out.insert(out.remove(at: n), at: 0)
        return out
    }
    /// À pied : 80 m par minute. On ne compte jamais plus de 45 min de marche : au-delà, on y va autrement.
    static let pace = 80.0, longestWalk = 45
    /// Le temps d'entrer, de commander et de boire son café avant la fermeture.
    static let stay = 20
    /// Sans distance connue (position refusée, ou hors des villes du guide) : il doit rester ouvert autant.
    static let unknownTrip = 45
    /// Les minutes qu'un café doit encore rester ouvert pour qu'on le conseille en premier.
    static func needed(meters: Double?) -> Int {
        guard let meters, meters.isFinite, meters >= 0 else { return unknownTrip }
        return min(longestWalk, Int((meters / pace).rounded(.up))) + stay
    }
    /// Ouvert pour `left` minutes encore : a-t-on le temps d'y aller et d'y boire un café ?
    static func reachable(left: Int, meters: Double?) -> Bool { left >= needed(meters: meters) }

    /// Une seule mention par café à la une, sous le titre de la rubrique : sa distinction (« Nouveau ! ») s'il en a une, sinon « pas encore visité ».
    /// « À découvrir » dit déjà qu'il reste à voir ; qu'il vient d'entrer au guide apprend quelque chose de plus. `marked` : sa photo porte une étiquette.
    static func unvisitedNote(_ cafe: Cafe, marked: Bool) -> Bool { !marked && cafe.unvisited == true }

    /// La part de la largeur que prend la photo de la une, contre le bord gauche ; le reste est à son nom. Un écran court la resserre :
    /// la photo, le nom et l'état tiennent alors au-dessus de la barre.
    static func lead(short: Bool) -> CGFloat { short ? 0.42 : 0.52 }
}
