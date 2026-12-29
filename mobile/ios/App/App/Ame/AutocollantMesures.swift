import CoreGraphics

/// La boîte réelle d’un dessin dans son carré, et le facteur qui lui donne le même poids à l’œil que ses voisins.
/// Un rectangle plein et un ovale étroit dessinés à la même largeur n’ont pas la même taille : on règle l’aire, pas le côté.
struct StickerFit: Equatable {
    /// En fractions du côté du dessin.
    let box: CGRect
    /// La part du carré couverte par l’encre.
    let ink: CGFloat
    let scale: CGFloat

    /// Un dessin sans mesure (fait pour le membre, ajouté depuis, ou le jeton de la maison) : il garde sa taille.
    static let neutral = StickerFit([30, 30, 940, 940, 660, 100])

    private init(_ v: [Int]) {
        let f = v.map { CGFloat($0) / 1000 }
        box = CGRect(x: f[0], y: f[1], width: f[2], height: f[3]); ink = f[4]; scale = CGFloat(v[5]) / 100
    }

    /// Par le chemin public du dessin, en PNG ou en SVG. Tout autre chemin est neutre, sans être cherché ni nommé.
    static func of(_ art: String?) -> StickerFit {
        let root = "/brand/stickers/"
        guard let art, art.hasPrefix(root) else { return neutral }
        let path = art.dropFirst(root.count), key = (path.hasPrefix("png/") ? path.dropFirst(4) : path).prefix { $0 != "." }
        return measured[String(key)].map(StickerFit.init) ?? neutral
    }

    /// Mesuré le 28/12/2026 dans Chromium (Playwright), sur chaque dessin public de public/brand/stickers rendu à 512 pixels : les pixels opaques à 10 % ou plus.
    /// x, y, largeur, hauteur et aire opaque en millièmes du carré, puis le facteur en centièmes.
    /// Facteur = 0,905 / racine quatrième de (aire de la silhouette découpée × aire de sa boîte), entre 0,86 et 1,16 ; 0,905 est la médiane.
    /// L’écart de taille perçue entre deux stickers passe de 31 % à 4 %. Les traductions (intl) ont presque les mêmes gabarits et ne servent pas dans l’app.
    static let measured: [String: [Int]] = [
        "01-first-sip": [31, 117, 938, 766, 612, 103],
        "02-bronze-5": [31, 137, 938, 727, 667, 102],
        "03-silver-10": [51, 31, 898, 939, 658, 98],
        "04-half-city": [29, 191, 941, 615, 468, 115],
        "05-local-legend": [31, 63, 947, 877, 457, 106],
        "06-city-complete-liege": [25, 182, 945, 639, 576, 108],
        "07-outremeuse": [23, 41, 953, 920, 738, 94],
        "08-hors-chateau": [33, 23, 934, 953, 676, 95],
        "09-centre-liege": [41, 23, 918, 953, 754, 94],
        "10-coffee-traveller": [35, 31, 930, 938, 680, 97],
        "11-explorer-50": [29, 213, 941, 574, 428, 116],
        "12-tamponne": [31, 160, 939, 678, 451, 113],
        "13-brand": [31, 156, 939, 688, 630, 105],
        "14-cafe-dabord": [29, 139, 941, 723, 532, 108],
        "15-jy-retourne": [29, 146, 941, 709, 478, 111],
        "16-moka": [92, 31, 814, 938, 750, 97],
        "17-bons-filtres": [29, 135, 941, 730, 489, 110],
        "18-matcha-club": [25, 156, 945, 689, 509, 110],
        "19-brunch": [29, 135, 939, 732, 530, 108],
        "20-lait-avoine": [31, 70, 938, 857, 714, 97],
        "21-pause-cafe": [29, 92, 939, 814, 751, 97],
        "22-pepites": [31, 127, 938, 744, 589, 105],
        "23-torrefie": [31, 61, 938, 881, 812, 94],
        "24-one-more": [29, 135, 941, 730, 550, 107],
        "25-explorer-100": [31, 145, 938, 711, 639, 104],
        "26-three-cities": [31, 146, 939, 707, 556, 107],
        "27-new-city": [31, 98, 938, 805, 611, 102],
        "28-weekend-cafe": [31, 76, 938, 850, 596, 102],
        "29-cafes-matin": [29, 148, 941, 705, 627, 104],
        "30-hors-sentiers": [31, 80, 938, 840, 611, 101],
        "31-tour-liege": [31, 43, 938, 912, 665, 97],
        "32-belgium-club": [31, 105, 938, 789, 726, 99],
        "33-cafe-velo": [31, 78, 939, 844, 525, 104],
        "34-random-cafe": [31, 102, 938, 797, 624, 102],
        "35-carnet-complet": [29, 107, 941, 785, 679, 99],
        "36-premier-tampon": [29, 78, 941, 844, 647, 100],
        "37-espresso-club": [31, 41, 938, 918, 847, 92],
        "38-flat-white": [35, 31, 932, 938, 683, 96],
        "39-cold-brew": [31, 109, 938, 781, 556, 105],
        "40-double-shot": [29, 31, 939, 938, 691, 96],
        "41-pas-de-deca": [31, 145, 938, 713, 657, 103],
        "42-decaf-club": [33, 31, 936, 938, 687, 96],
        "43-grand-bonheur": [29, 170, 941, 660, 502, 111],
        "44-coffee-date": [31, 96, 938, 811, 604, 102],
        "45-cafe-prefere": [31, 137, 939, 729, 554, 107],
        "46-specialite": [31, 43, 938, 914, 499, 104],
        "47-pour-over": [31, 182, 939, 639, 509, 112],
        "48-bonjour-cafe": [31, 96, 939, 811, 620, 101],
        "49-rebonjour": [20, 31, 967, 930, 711, 94],
        "eclaireurs/a-la-bonne-heure": [43, 25, 914, 947, 666, 97],
        "eclaireurs/coup-de-pouce": [80, 27, 840, 943, 641, 99],
        "eclaireurs/denicheur-de-pepites": [47, 29, 906, 945, 655, 97],
        "eclaireurs/eclaireur": [29, 27, 941, 945, 711, 94],
        "eclaireurs/guide-du-coin": [51, 29, 898, 943, 664, 97],
        "eclaireurs/la-redaction": [33, 25, 934, 947, 642, 97],
        "eclaireurs/oeil-de-lynx": [80, 27, 840, 947, 673, 98],
        "eclaireurs/paparazzi": [29, 33, 943, 934, 683, 96],
        "partenaires/sticker-yoshclub": [14, 33, 961, 963, 812, 91],
        "premium/premium-ardoise": [31, 23, 938, 953, 647, 97],
        "premium/premium-ca-moud": [72, 21, 855, 957, 540, 102],
        "premium/premium-chevaliere": [21, 35, 957, 930, 681, 96],
        "premium/premium-decaf": [21, 96, 957, 809, 604, 102],
        "premium/premium-derniere": [21, 51, 957, 898, 641, 98],
        "premium/premium-doppio": [23, 39, 953, 924, 703, 95],
        "premium/premium-hors-service": [21, 139, 957, 723, 574, 105],
        "premium/premium-moka-retro": [64, 23, 873, 953, 594, 100],
        "premium/premium-oat-couture": [49, 21, 902, 957, 691, 96],
        "premium/premium-solo": [23, 90, 953, 820, 574, 103],
        "premium/premium-terrasse": [23, 21, 953, 957, 585, 98],
        "premium/premium-turbo": [21, 123, 957, 754, 434, 110],
        "quartiers/belle-ile": [92, 53, 816, 869, 651, 102],
        "quartiers/centre": [21, 25, 955, 949, 699, 95],
        "quartiers/guillemins": [23, 37, 953, 926, 751, 93],
        "quartiers/longdoz-mediacite": [23, 33, 953, 934, 738, 94],
        "quartiers/saint-jacques-avroy": [27, 23, 945, 953, 766, 93],
        "quartiers/saint-paul-cathedrale": [96, 23, 809, 953, 606, 101],
    ]
}
