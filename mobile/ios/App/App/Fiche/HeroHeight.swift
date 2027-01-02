import CoreGraphics

// La photo en tête d'une fiche : debout, en 3:4 pleine largeur, la même pour tous les cafés (Quentin, 02/01/2027), et ce qui se range dessous au premier
// écran. Aucune interface ici : le calcul se vérifie seul (mobile/ios/tests/fiche-test.swift).

struct HeroHeight: Equatable {
    /// Largeur sur hauteur de la photo. nil : pas encore connue, on la prend debout, comme la plupart.
    var ratio: CGFloat?
    /// Pas de photo du tout : le dessin de repli.
    var bare = false
    /// Le point focal de la première photo, de 0 (son haut) à 1 (son bas) : la donnée du guide (`focal.y` du contrat, docs/api-mobile.md). nil : le
    /// guide n'en a pas posé ; on ne le devine jamais, et `focus` garde alors son repli léger.
    var focal: CGFloat?

    /// Ce que les commandes du haut réservent sous l'heure (`screenTop`) : la photo passe dessous, elles flottent sur elle.
    static let bar: CGFloat = 64
    /// La déchirure du bandeau mord d'autant sur le bas du cadre : il est plus haut d'autant, et le 3:4 reste entier au-dessus.
    static let tear: CGFloat = 12
    /// Le Cobalt sous le nom.
    static let foot: CGFloat = 12
    /// La hauteur la plus grande d'un nom d'une ligne.
    static let line: CGFloat = 92
    /// La barre basse et ce qui la porte.
    static let dock: CGFloat = 85
    /// Le bandeau sans le nom : le quartier et les commandes (46), le Cobalt du pied, et un peu d'air avant la barre.
    private static let band: CGFloat = 46 + foot + 4
    /// Le moins qu'on laisse au nom : deux lignes se lisent encore.
    private static let least: CGFloat = 74

    /// Ce qu'on voit de la photo, sous la bande de l'heure (`clock`) : le 3:4 entier, plus ce que la déchirure mord, tant que le nom tient au-dessus de la
    /// barre ; sur un petit écran elle cède juste ce qu'il faut, jamais sous un 4:3. Ni le format d'origine, ni le nom, ni un bon n'y changent rien.
    /// `huge` : très grand texte, le 4:3, pour que l'état et les actions ne partent pas trop loin.
    static func visible(width: CGFloat, screen: CGFloat, clock: CGFloat, huge: Bool = false) -> CGFloat {
        let low = min((width * 0.75).rounded() + tear, max(120, (screen / 2).rounded())) // un écran large et bas : jamais plus de la moitié
        return huge ? low : max(low, min((width * 4 / 3).rounded() + tear, screen - clock - dock - band - least))
    }
    /// La hauteur que le nom peut prendre sous cette photo, sans passer derrière la barre : deux lignes, ou une pour un seul mot.
    static func budget(words: Bool, photo: CGFloat, screen: CGFloat, clock: CGFloat) -> CGFloat {
        min(words ? 126 : line, max(least, screen - clock - dock - band - photo))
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

    /// Les intercalaires au premier écran : entiers au-dessus de la barre, ou pas du tout. `block` : la photo, le nom et ce qui se décide ;
    /// `strip` : les intercalaires ; `room` : la place entre les commandes du haut et la réserve de la barre ; `below` : cette réserve, jusqu'au bord.
    /// Rend où les intercalaires doivent commencer pour être sous l'écran ; nil : ils tiennent, rien ne bouge.
    static func fold(block: CGFloat, strip: CGFloat, room: CGFloat, below: CGFloat) -> CGFloat? {
        guard block > 0, strip > 0, block + strip > room + air else { return nil }
        return room + below
    }
    /// Ce dont chaque pièce descend à l'ouverture, puis, en dernier, les intercalaires : la première que la barre couperait emporte tout ce qui la suit,
    /// d'un même pas. `pieces` : leur haut et leur hauteur à leur place, sans décalage.
    static func rests(_ pieces: [(top: CGFloat, height: CGFloat)], block: CGFloat, strip: CGFloat, room: CGFloat, below: CGFloat) -> [CGFloat] {
        var rest: CGFloat = 0
        let each = pieces.map { piece -> CGFloat in
            if rest == 0 { rest = push(top: piece.top, height: piece.height, room: room, below: below) }
            return rest
        }
        return each + [rest > 0 ? rest : fold(block: block, strip: strip, room: room, below: below).map { max(0, $0 - block) } ?? 0] // déjà sous l'écran : rien à descendre
    }
    /// Une pièce du premier écran (les actions, le bon, l'empreinte du jour) : entière au-dessus du tampon, ou sous l'écran, jamais coupée par la barre. `top` : son
    /// haut, compté depuis celui de la page. Rend ce dont elle doit descendre ; 0 : elle tient, ou elle est déjà dessous.
    /// `clear` : hors de la fiche, la ligne est le bas de la zone sûre (`room`), au-dessus du sommet du tampon.
    static func push(top: CGFloat, height: CGFloat, room: CGFloat, below: CGFloat, clear: Bool = false) -> CGFloat {
        let limit = clear ? room : room + below - dock + 1 // sur la fiche : le sommet de la barre
        // Une pièce qui commence dans la bande de la barre descend aussi : son haut dépasserait de la capsule.
        guard height > 0, room > 0, top < room + below, top + height > limit + 0.01 else { return 0 } // le même bas, additionné dans un autre ordre, dépasse d’un arrondi
        return room + below - top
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
    /// Ce dont les intercalaires peuvent mordre sur la réserve de la barre : leur pied s'arrête au-dessus de la capsule (17 pt sous la réserve), et seul le
    /// dôme du tampon passe devant lui, sous les mots. À 6, un point de trop à 430 de large ouvrait 179 pt de vide sous l'empreinte du jour (RT-43-01).
    static let air: CGFloat = 16
}
