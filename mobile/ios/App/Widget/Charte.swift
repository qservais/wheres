// Cibles : App, Widget
// La charte commune aux widgets, à l'écran verrouillé et au Coffee Tour. Pur dessin : aucune donnée, aucun réseau.
// L'app ne s'en sert qu'en Debug, pour montrer les widgets à l'écran (recette).
import CoreText
import SwiftUI
import WidgetKit

enum Charte { // design/tokens.json : l'extension n'a pas DesignTokens.swift
    static let crema = Color(red: 0xF5 / 255, green: 0xED / 255, blue: 0xDA / 255)
    static let espresso = Color(red: 0x1B / 255, green: 0x17 / 255, blue: 0x14 / 255)
    static let cobalt = Color(red: 0x20 / 255, green: 0x44 / 255, blue: 0xB8 / 255)
    static let miel = Color(red: 0xF5 / 255, green: 0xC2 / 255, blue: 0x32 / 255)
    static let praline = Color(red: 0xF3 / 255, green: 0xA5 / 255, blue: 0xBC / 255)
    static let tomate = Color(red: 0xEC / 255, green: 0x4C / 255, blue: 0x2F / 255)
    /// La fibre du papier, le long d'une déchirure.
    static let fibre = Color(red: 0xFF / 255, green: 0xFD / 255, blue: 0xF7 / 255)

    static let bowlby = "BowlbyOne-Regular"
    /// Bowlby One en capitales : `texte.uppercased()`. Pour remplir une place donnée : `TitreCale`.
    static func titre(_ size: CGFloat) -> Font { .custom(bowlby, size: size, relativeTo: .headline) }
    /// Une courte note à la main, quatre mots au plus, jamais la seule source d'une information.
    static func feutre(_ size: CGFloat) -> Font { .custom(main, size: size, relativeTo: .footnote) }
    /// Permanent Marker, déclaré dans Info.plist comme Bowlby One. Enregistré à la volée, il rend le widget blanc : iOS relit la vue archivée hors de
    /// l'extension, n'y trouve pas la police et rejette l'image (badTimelineData). L'app, elle, le lit dans l'extension. À défaut, Marker Felt.
    private static let main: String = {
        #if canImport(UIKit)
        let nom = "PermanentMarker-Regular"
        if UIFont(name: nom, size: 12) == nil, let url = paquet.url(forResource: nom, withExtension: "ttf") { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        if UIFont(name: nom, size: 12) != nil { return nom }
        #endif
        return "MarkerFelt-Thin"
    }()
    /// Le cadre d'un widget ne grandit pas : au-delà, le nom du café et la distance seraient coupés.
    static let texteMax = DynamicTypeSize.xLarge
    /// La marge du papier, la même sur tous les objets (marges du système coupées : `contentMarginsDisabled`).
    static let marge: CGFloat = 14

    // De nuit : papier Espresso, encre Crema, titres Miel (le Cobalt y serait illisible).
    static func papier(_ scheme: ColorScheme) -> Color { scheme == .dark ? espresso : crema }
    static func encre(_ scheme: ColorScheme) -> Color { scheme == .dark ? crema : espresso }
    static func accent(_ scheme: ColorScheme) -> Color { scheme == .dark ? miel : cobalt }

    /// Où sont les dessins : dans l'extension. L'app, elle, va les lire dans l'extension qu'elle embarque : rien n'est copié deux fois.
    static let paquet: Bundle = {
        if Bundle.main.bundlePath.hasSuffix(".appex") { return .main }
        return Bundle.main.builtInPlugInsURL.flatMap { Bundle(url: $0.appendingPathComponent("CafeWidget.appex")) } ?? .main
    }()
    static func dessin(_ nom: String) -> Image { Image(decorative: nom, bundle: paquet) }
}

// MARK: Ce que le système fait de nos couleurs

/// Un même objet, cinq tirages. Il se lit une fois, en haut de l'objet, par `Tirage { rendu in … }`.
enum Rendu: Equatable, CaseIterable {
    /// Papier et couleurs.
    case jour, nuit
    /// En veille (StandBy) : couleurs gardées, papier retiré, fond noir.
    case veille
    /// Teinté ou transparent : une seule encre, papier retiré. iOS n'y garde que l'opacité : un aplat y avalerait ce qu'il porte.
    case teinte
    /// Écran verrouillé : une seule encre, claire.
    case verrou

    init(scheme: ColorScheme, mode: WidgetRenderingMode, fond: Bool) {
        if mode == .vibrant { self = .verrou } else if mode != .fullColor { self = .teinte } else if !fond { self = .veille } else { self = scheme == .dark ? .nuit : .jour }
    }

    /// L'aplat est là : on peut poser de l'encre dessus, et une couture se voit.
    var aplats: Bool { self == .jour || self == .nuit }
    /// Une seule encre : dessins au trait, pas de couleur propre.
    var monochrome: Bool { self == .teinte || self == .verrou }
    /// `jour` sur le papier Crema, `nuit` sur le noir, et l'encre du système quand il n'y en a qu'une.
    func encre(_ jour: Color, nuit: Color) -> Color { monochrome ? .primary : self == .jour ? jour : nuit }
    var texte: Color { encre(Charte.espresso, nuit: Charte.crema) }
    var titre: Color { encre(Charte.cobalt, nuit: Charte.miel) }
}

/// Lit le rendu du système et le donne à l'objet. `.environment(\.renduImpose, .teinte)` le fixe : aperçus et recette.
struct Tirage<Objet: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var fond
    @Environment(\.renduImpose) private var impose
    @ViewBuilder let objet: (Rendu) -> Objet
    var body: some View { objet(impose ?? Rendu(scheme: scheme, mode: mode, fond: fond)) }
}

private struct RenduImpose: EnvironmentKey { static let defaultValue: Rendu? = nil }
extension EnvironmentValues { var renduImpose: Rendu? { get { self[RenduImpose.self] } set { self[RenduImpose.self] = newValue } } }

extension View {
    /// Le papier d'un widget. Il va dans le fond du système, qui le retire en veille et en teinté ; le widget coupe ses marges (`contentMarginsDisabled`),
    /// donc papier et objet ont le même cadre : une couture tombe juste sous ce qui la traverse.
    @ViewBuilder func fondDeWidget<Fond: View>(@ViewBuilder _ fond: () -> Fond) -> some View {
        if #available(iOS 17.0, macOS 14.0, *) { containerBackground(for: .widget, content: fond) }
        else { frame(maxWidth: .infinity, maxHeight: .infinity).background(content: fond) }
    }
}

// MARK: Le titre

/// Bowlby One en capitales, à la plus grande taille qui tient dans la place donnée : une à trois lignes, aucun mot coupé.
/// Il prend toute la place offerte et s'y cale selon `alignment`. `plafond` : la taille à ne pas dépasser. VoiceOver lit le texte d'origine.
struct TitreCale: View {
    let text: String
    var plafond: CGFloat = 60
    var lignes = 3
    var alignment = Alignment.topLeading

    var body: some View {
        GeometryReader { g in
            let coupe = CoupeTitre(text, dans: g.size, plafond: plafond, lignes: lignes)
            ZStack(alignment: Alignment(horizontal: alignment.horizontal, vertical: .top)) {
                ForEach(coupe.lignes.indices, id: \.self) { i in
                    Text(coupe.lignes[i]).font(.custom(Charte.bowlby, fixedSize: coupe.taille)).fixedSize()
                        .offset(y: coupe.bases[i] - CoupeTitre.montant * coupe.taille)
                }
            }
            .frame(width: g.size.width, height: coupe.hauteur, alignment: Alignment(horizontal: alignment.horizontal, vertical: .top))
            .frame(width: g.size.width, height: g.size.height, alignment: alignment)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(text)
    }
}

/// La coupe d'un titre : quels mots par ligne, à quelle taille, et où poser chaque ligne.
struct CoupeTitre: Equatable {
    private(set) var lignes: [String] = [], taille: CGFloat = 0
    /// La ligne de base de chaque ligne, depuis le haut, et la hauteur d'encre en tout.
    private(set) var bases: [CGFloat] = [], hauteur: CGFloat = 0

    /// Bowlby One, en parts de sa taille : ses capitales, l'accent au-dessus, la cédille dessous, le jour entre deux lignes, et le haut de sa boîte.
    static let capitales: CGFloat = 0.742, accent: CGFloat = 0.35, cedille: CGFloat = 0.25, jour: CGFloat = 0.16
    static let montant: CGFloat = CTFontGetAscent(police) / 100
    private static let police = CTFontCreateWithName(Charte.bowlby as CFString, 100, nil)

    init(_ texte: String, dans place: CGSize, plafond: CGFloat, lignes most: Int, mesure: (String) -> CGFloat = CoupeTitre.largeur) {
        var mots = [String]()
        for mot in texte.uppercased(with: Locale(identifier: "fr")).split(whereSeparator: \.isWhitespace).map(String.init) {
            if let last = mots.last, ["?", "!", ":", "&", "»"].contains(mot) || last == "«" { mots[mots.count - 1] = last + "\u{00A0}" + mot } else { mots.append(mot) } // un signe seul ne passe pas à la ligne
        }
        guard !mots.isEmpty, place.width > 0, place.height > 0 else { return }
        for n in 1...max(1, min(most, mots.count)) {
            for coupe in Self.coupes(mots[...], n) {
                let large = coupe.map(mesure).max() ?? 1, (bases, haut) = Self.poser(coupe)
                let taille = min(plafond, place.width / max(large, 0.01), place.height / haut)
                if taille > self.taille + 0.01 { lignes = coupe; self.taille = taille; self.bases = bases.map { $0 * taille }; hauteur = haut * taille }
            }
        }
    }

    /// Pour une taille de 1.
    /// Dès qu'une ligne après la première porte un accent, toutes prennent sa place : le même pas d'une ligne à l'autre (« THE / COFFEE / LIÈGE »
    /// se lisait serré puis large).
    private static func poser(_ lignes: [String]) -> (bases: [CGFloat], hauteur: CGFloat) {
        var y: CGFloat = 0, bases: [CGFloat] = []
        let egal = lignes.count > 2 && lignes.dropFirst().contains(where: accentue)
        for (i, ligne) in lignes.enumerated() {
            y += (i == 0 ? 0 : jour) + (accentue(ligne) || egal && i > 0 ? accent : 0) + capitales
            bases.append(y)
            if ligne.contains("Ç") { y += cedille }
        }
        return (bases, y)
    }
    private static func accentue(_ s: String) -> Bool { s.decomposedStringWithCanonicalMapping.unicodeScalars.contains { (0x300...0x36F).contains($0.value) && $0.value != 0x327 } }
    private static func coupes(_ mots: ArraySlice<String>, _ n: Int) -> [[String]] {
        guard n > 1 else { return [[mots.joined(separator: " ")]] }
        return (1...(mots.count - n + 1)).flatMap { k in coupes(mots.dropFirst(k), n - 1).map { [mots.prefix(k).joined(separator: " ")] + $0 } }
    }
    static func largeur(_ s: String) -> CGFloat {
        let ligne = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): police]))
        return CGFloat(CTLineGetTypographicBounds(ligne, nil, nil, nil)) / 100
    }
}

// MARK: Le papier

/// Une feuille déchirée en haut, nette ailleurs. La même main que `TornEdge` de l'app, et toujours la même déchirure pour une `graine`.
struct Dechirure: Shape {
    /// La plus grande dent, prise dans le cadre.
    var dents: CGFloat = 8
    var graine = 7

    func path(in r: CGRect) -> Path {
        var state = abs(graine % 200_003) * 7919 + 13, x: CGFloat = 0, drift: CGFloat = 0
        func next() -> CGFloat { state = state * 16_807 % 2_147_483_647; return CGFloat(state) / 2_147_483_647 }
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            while x < r.width {
                drift = max(-1, min(1, drift + (next() - 0.5) * 0.9))
                p.addLine(to: CGPoint(x: r.minX + x, y: r.minY + max(0, min(1, 0.5 + drift * 0.36 + (next() - 0.5) * 0.34)) * dents))
                x += 11 * (0.35 + next() * 1.1)
            }
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY + dents / 2))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

/// La feuille et sa fibre claire, qui dépasse de 2 pt le long de la déchirure.
struct FeuilleDechiree: View { // « Feuille » est déjà le nom d'un type de l'app (Shared/LivretModel.swift)
    let couleur: Color
    var dents: CGFloat = 8
    var graine = 7
    var body: some View {
        ZStack {
            Dechirure(dents: dents, graine: graine).fill(Charte.fibre)
            Dechirure(dents: dents, graine: graine &+ 3).fill(couleur).padding(.top, 2.5)
        }
        .accessibilityHidden(true)
    }
}

// MARK: Les dessins

/// Un personnage de la maison, tel que dessiné. En couleurs, découpé aux ciseaux dans du papier Crema : il se lit sur tout aplat et peut traverser une couture.
/// En teinté, son trait seul. À l'écran verrouillé : `Silhouette-…`. Dessins : scripts/widgets-dessins.mjs.
struct Personnage: View {
    /// Mascotte, Pause, Guet, Collection, Ferme.
    let pose: String
    let rendu: Rendu
    var body: some View {
        if rendu.monochrome { Charte.dessin(pose).renderingMode(.template).resizable().scaledToFit().foregroundStyle(.primary) }
        else { Charte.dessin("\(pose)-coupe").resizable().scaledToFit() }
    }
}

// MARK: Les formats

/// La forme d'un objet. `WidgetFamily` n'a pas les formats verrouillés hors d'iOS, et l'app ne peut pas la fixer pour un aperçu.
enum Format {
    case petit, moyen, grand, rond, bandeau, ligne
    init(_ family: WidgetFamily) {
        switch family {
        case .systemMedium: self = .moyen
        case .systemLarge, .systemExtraLarge: self = .grand
        #if os(iOS)
        case .accessoryCircular: self = .rond
        case .accessoryRectangular: self = .bandeau
        case .accessoryInline: self = .ligne
        #endif
        default: self = .petit
        }
    }
    var verrou: Bool { self == .rond || self == .bandeau || self == .ligne }
}

extension View {
    /// Un objet se compose comme une affiche : chaque pièce a son cadre, depuis le coin haut gauche.
    func cadre(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ alignment: Alignment = .topLeading) -> some View {
        frame(width: max(0, w), height: max(0, h), alignment: alignment).offset(x: x, y: y)
    }
}

// MARK: L'écran verrouillé

/// Un rond : une silhouette et une seule donnée.
struct MedaillonVerrou: View {
    let silhouette: String
    var texte: String?
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            GeometryReader { g in
                let d = min(g.size.width, g.size.height)
                Charte.dessin(silhouette).resizable().scaledToFit().cadre(d * (texte == nil ? 0.14 : 0.23), d * (texte == nil ? 0.13 : 0.07), d * (texte == nil ? 0.72 : 0.54), d * (texte == nil ? 0.72 : 0.54), .center)
                if let texte { TitreCale(text: texte, plafond: d * 0.26, lignes: 1, alignment: .center).cadre(d * 0.13, d * 0.63, d * 0.74, d * 0.22).privacySensitive() }
            }
        }
    }
}

/// Un bandeau : une silhouette, un titre, et au plus une ligne.
struct BandeauVerrou: View {
    let silhouette: String, titre: String
    var ligne: String?
    /// Deux pour une phrase : le titre lui laisse la place.
    var lignes = 1
    var body: some View {
        HStack(spacing: 6) {
            Charte.dessin(silhouette).resizable().scaledToFit().frame(width: 52)
            VStack(alignment: .leading, spacing: 3) {
                TitreCale(text: titre, plafond: 34, lignes: ligne == nil ? 3 : 2, alignment: ligne == nil ? .leading : .bottomLeading).widgetAccentable()
                if let ligne { Text(ligne).font(.subheadline.weight(.bold)).lineLimit(lignes).minimumScaleFactor(0.7).layoutPriority(1) }
            }
            .privacySensitive()
            .padding(.vertical, 2)
        }
    }
}
