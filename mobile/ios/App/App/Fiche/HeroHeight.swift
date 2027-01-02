import CoreGraphics

// La hauteur de la photo en tête d'une fiche : décidée une fois, avant la première image, et jamais reprise ensuite. L'état, l'adresse et les deux
// actions doivent tenir au-dessus de la barre. Aucune interface ici : le calcul se vérifie seul (mobile/ios/tests/fiche-test.swift).

struct HeroHeight: Equatable {
    /// Largeur sur hauteur de la photo. nil : pas encore connue, on la prend debout, comme la plupart.
    var ratio: CGFloat?
    /// Pas de photo du tout : le dessin de repli.
    var bare = false
    /// Fermé pour de bon : rien à décider dessous.
    var closed = false
    /// Un bon à présenter prend sa part de l'écran. Il arrive souvent après la photo : vrai dès qu'il peut y en avoir un.
    var bon = false
    /// Le point focal de la première photo, de 0 (son haut) à 1 (son bas) : la donnée du guide (`focal.y` du contrat, docs/api-mobile.md). nil : le
    /// guide n'en a pas posé ; on ne le devine jamais, et `focus` garde alors son repli léger.
    var focal: CGFloat?

    /// Ce que les commandes du haut réservent sous l'heure (`screenTop`) : la photo passe dessous, elles flottent sur elle.
    static let bar: CGFloat = 64
    /// La déchirure du bandeau mord d'autant sur le bas de la photo.
    static let tear: CGFloat = 12
    /// Le Cobalt sous le nom.
    static let foot: CGFloat = 16
    /// La hauteur la plus grande d'un nom d'une ligne.
    static let line: CGFloat = 92
    /// Ce qui suit la photo sans compter le nom : le bandeau (62), puis l'état, l'adresse et ses deux notes, les deux actions, le ticket (258).
    static let under: CGFloat = 46 + foot + 258
    /// La barre basse et ce qui la porte.
    static let dock: CGFloat = 85
    /// L'écran de référence des maquettes.
    private static let sheet: CGFloat = 393

    /// Du haut de l'écran à la couture, à 393 de large.
    private var full: CGFloat {
        if closed { return 300 }
        if bare { return 290 }
        let shape = ratio ?? 0.8
        return shape < 0.95 ? 366 : shape <= 1.25 ? 330 : 292
    }

    /// Ce qu'on voit de la photo, sous la bande de l'heure (`clock`). `name` : la hauteur du nom dans le bandeau ; `huge` : très grand texte.
    func visible(width: CGFloat, screen: CGFloat, clock: CGFloat, name: CGFloat, huge: Bool = false) -> CGFloat {
        // Très grand texte : la page défile, la photo garde un cadre de la maison, le plus large permis (1,34) et jamais plus de 42 % de l'écran. À 176 pt
        // de haut, elle faisait 2,2 de large et sciait le sujet ; en 4:5 entier, elle chasserait l'état et « Tamponner » du premier écran.
        if huge { return max(176, min(width / 1.34, screen * 0.42)).rounded() }
        let k = width / Self.sheet
        var tall = full * k
        if screen < 700 { tall *= 0.8 }
        if bon, !closed { tall = min(tall, max(240 * k, screen - Self.dock - Self.under - name)) } // le ticket tient au-dessus de la barre
        tall = min(tall, screen / 2) // un écran large et bas : la photo n'en prend jamais plus de la moitié
        return max(120, (tall - clock).rounded())
    }

    /// Ce qu'une photo debout peut perdre par le haut, en part de sa hauteur : l'enseigne d'une façade est sous cette ligne, le rez-de-chaussée dessous.
    private static let sign: CGFloat = 0.29
    /// Le plus bas que la fenêtre descend sans point focal : deux tiers, un décalage léger (38 pt sur une photo de 524 à 393 de large).
    private static let lowest: CGFloat = 2 / 3
    /// Règle : le point focal du guide décide toujours ; sans lui, seule une photo debout descend, d'un sixième au plus, et jamais en coupant plus de 29 % de son haut.
    /// Rend où tombe la première photo dans sa fenêtre, de 0 (son haut) à 1 (son bas), comme `object-position` sur le site. Centrée, une photo debout
    /// garde les étages et scie ce qui est posé sur le trottoir : la fenêtre descend donc vers la rue. Une fenêtre trop basse pour garder à la fois
    /// l'enseigne et la rue reste centrée : rien ne dit lequel des deux est le sujet. Le reste (carrée, couchée, dessin) aussi.
    func focus(width: CGFloat, visible: CGFloat) -> CGFloat {
        if let focal, !bare, focal.isFinite { return min(1, max(0, focal)) }
        let shape = ratio ?? 0.8
        guard !bare, shape < 0.95, width > 0, visible > 0 else { return 0.5 }
        let share = visible * shape / width // la part de la photo qu'on voit
        guard share < 1 else { return 0.5 }
        return min(Self.lowest, max(0.5, Self.sign / (1 - share)))
    }

    /// Les intercalaires au premier écran : entiers au-dessus du tampon de la barre, ou pas du tout. `block` : la photo, le nom et ce qui se décide ;
    /// `strip` : les intercalaires ; `room` : la place entre les commandes du haut et la réserve de la barre ; `below` : cette réserve, jusqu'au bord.
    /// Rend la hauteur que le bloc doit prendre pour que les intercalaires commencent sous l'écran ; nil : ils tiennent, rien ne bouge.
    static func fold(block: CGFloat, strip: CGFloat, room: CGFloat, below: CGFloat) -> CGFloat? {
        guard block > 0, strip > 0, block + strip > room + air else { return nil }
        return room + below
    }
    /// Une pièce du premier écran (le bon, l'empreinte du jour) : entière au-dessus du tampon, ou sous l'écran, jamais coupée par la barre. `top` : son
    /// haut, compté depuis celui de la page. Rend ce dont elle doit descendre ; 0 : elle tient, ou elle est déjà dessous.
    /// `clear` : hors de la fiche, la ligne est le bas de la zone sûre (`room`), au-dessus du sommet du tampon.
    static func push(top: CGFloat, height: CGFloat, room: CGFloat, below: CGFloat, clear: Bool = false) -> CGFloat {
        let limit = clear ? room : room + below - dock + 1 // sur la fiche : la même ligne que celle où `visible` pose le bas du bon
        // Hors de la fiche, une pièce qui commence dans la bande de la barre descend aussi : son haut dépasserait de la capsule.
        guard height > 0, room > 0, top < (clear ? room + below : limit), top + height > limit + 0.01 else { return 0 } // le même bas, additionné dans un autre ordre, dépasse d’un arrondi
        return room + below - top
    }
    /// Le contenu sous les intercalaires : à l'ouverture, sa première rangée (`need`, avec ses marges) est entière au-dessus de la barre, ou tout commence
    /// sous l'écran. Ce qu'on défile (`y`) le ramène d'autant à sa place : aucun vide ne reste sous les intercalaires. Un décalage à l'image, jamais de la
    /// hauteur en plus. `top` : le bas des intercalaires, compté depuis le haut de la page.
    static func drop(top: CGFloat, need: CGFloat, y: CGFloat, room: CGFloat, below: CGFloat) -> CGFloat {
        guard top > 0 else { return 0 }
        return max(0, push(top: top, height: need, room: room, below: below, clear: true) - max(0, y))
    }
    /// Une pièce de la une de l'Accueil. `least` : la photo, et ce qu'elle garde au moins. `command` : ce qui se touche ; `minor` : pour elle, la photo ne cède rien.
    struct Row: Equatable { var height: CGFloat, least: CGFloat? = nil, command = false, minor = false }
    /// La une posée sous l'en-tête (`from`, sa hauteur) : la photo rend d'abord de la place à autant de commandes qu'elle peut ; celle qui ne tient
    /// toujours pas entière au-dessus de la barre commence sous l'écran (`push`). `room` nul : pas de barre par-dessus la page, rien ne bouge.
    /// `calm` : l'en-tête sans le bandeau « Hors ligne ». Quand il arrive, la photo peut céder, jamais grandir : la page ne se recompose pas sous les yeux.
    static func column(_ rows: [Row], from: CGFloat, calm: CGFloat? = nil, room: CGFloat, below: CGFloat) -> [(top: CGFloat, height: CGFloat)] {
        var heights = rows.map(\.height)
        if room > 0, let photo = rows.firstIndex(where: { $0.least != nil }), let least = rows[photo].least {
            let whole = heights
            func gives(_ from: CGFloat) -> CGFloat {
                // Aucune commande ne tient : elle cède encore pour ce qu'elle porte (le nom, l'horaire).
                for k in rows.indices.reversed() where k == photo || k > photo && rows[k].command && !rows[k].minor {
                    let over = from + whole[0...k].reduce(0, +) - room
                    if over <= max(0, whole[photo] - least) { return max(0, over) }
                }
                return 0
            }
            heights[photo] -= max(gives(from), calm.map(gives) ?? 0)
        }
        var top: CGFloat = 0
        return rows.indices.map { i in
            let behind = room + capsule - heights[i] / 2
            if rows[i].minor, room > 0, heights[i] <= 48.5, top + from + heights[i] > room, top + from <= behind { top = behind - from } // tout entière derrière la capsule : la page ne se troue pas
            else if rows[i].command { top += push(top: from + top, height: heights[i], room: room, below: below, clear: true) }
            defer { top += heights[i] }
            return (top, heights[i])
        }
    }
    /// Du bas de la zone sûre au milieu de la capsule.
    static let capsule: CGFloat = 42
    /// Le bas de la une, pour que la barre ne coupe jamais le premier mot du bloc suivant : sa tête (`head`) se lit entière au-dessus, ou elle commence
    /// sous l'écran, et l'on ne voit que sa couleur. `end` : où finit la une ; `tail` : de là au premier mot.
    static func foot(end: CGFloat, from: CGFloat, room: CGFloat, below: CGFloat, tail: CGFloat, head: CGFloat = 64) -> CGFloat {
        let word = from + end + tail
        return room > 0 && word + head > room && word < room + below ? room + below - from - tail : end
    }
    /// Ce dont les intercalaires peuvent mordre sur la réserve de la barre sans toucher le sommet du tampon.
    static let air: CGFloat = 6
}
