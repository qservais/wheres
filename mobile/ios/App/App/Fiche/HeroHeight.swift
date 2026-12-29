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
        if huge { return 176 }
        let k = width / Self.sheet
        var tall = full * k
        if screen < 700 { tall *= 0.8 }
        if bon, !closed { tall = min(tall, max(240 * k, screen - Self.dock - Self.under - name)) } // le ticket tient au-dessus de la barre
        tall = min(tall, screen / 2) // un écran large et bas : la photo n'en prend jamais plus de la moitié
        return max(120, (tall - clock).rounded())
    }
}
