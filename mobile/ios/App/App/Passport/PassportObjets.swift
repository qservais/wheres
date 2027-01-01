import SwiftUI

// Ce qui est posé autour du livret : le journal, la planche de stickers, et plus bas la pochette avec le reste des papiers.

/// Le journal et la planche, côte à côte sur la table, un rien de travers.
struct PassportObjets: View {
    let passport: Passport
    let stickers: [Passport.Sticker]
    let store: ExploreStore
    let wide: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize, half = (wide - T.s3) / 2
        let line = big ? AnyLayout(VStackLayout(spacing: T.s3)) : AnyLayout(HStackLayout(alignment: .top, spacing: T.s3))
        line {
            CarnetDeRoute(last: passport.recent.first, store: store, wide: half).rotationEffect(.degrees(big ? 0 : -1.5))
            PlancheObjet(count: stickers.count, stickers: Array(stickers.prefix(2)), wide: half).rotationEffect(.degrees(big ? 0 : 1.2))
        }
        .fixedSize(horizontal: false, vertical: true) // la même hauteur pour les deux
    }
}

/// Posé sur la table : l'ombre est un aplat, et l'objet s'enfonce à peine sous le doigt.
private struct ObjetPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .background { T.espresso.opacity(0.2).offset(y: down && !still ? 1 : 4) }
            .scaleEffect(down && !still ? 0.985 : 1).opacity(down && still ? 0.8 : 1).animation(Motion.touch, value: down)
    }
}

/// Le journal : un bloc perforé, sa marge rouge, le dernier passage au feutre et la photo de ce café.
private struct CarnetDeRoute: View {
    let last: Passport.Visit?
    @ObservedObject var store: ExploreStore
    let wide: CGFloat
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    private var photo: Cafe.Photo? { last.flatMap { v in store.cafes.first { $0.slug == v.place.slug && $0.citySlug == v.place.city }?.photo } }

    var body: some View {
        let framed = !size.isAccessibilitySize && wide >= 160 && photo != nil
        Button { router.go("/fr/passport/journal/") } label: {
            VStack(alignment: .leading, spacing: T.s1) {
                Text("Journal".poster).font(.custom("BowlbyOne-Regular", size: 19, relativeTo: .title3)).foregroundStyle(T.cobalt).lineLimit(1).minimumScaleFactor(0.6)
                words(beside: framed)
            }
            .padding(.leading, 36).padding(.trailing, T.s2).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
            .background { ZStack(alignment: .leading) { T.paperHi; Perfore() } }
            .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 1) }
            .overlay(alignment: .bottomTrailing) { if framed, let last, let photo { print(photo, of: last, wide: tirage) } }
        }
        .buttonStyle(ObjetPress())
        .accessibilityElement(children: .ignore).accessibilityLabel("Tout mon journal").accessibilityValue(spoken).accessibilityAddTraits(.isButton).accessibilityInputLabels(["Journal", "Tout mon journal"])
    }
    /// Le tirage de ce café, glissé sous le bord du bloc : il en dépasse un peu.
    private func print(_ photo: Cafe.Photo, of last: Passport.Visit, wide: CGFloat) -> some View {
        PrintedPhoto(photo, key: last.place.slug, width: 320, ratio: PhotoFrame.portrait).frame(width: wide).padding(4).background(T.paperHi)
            .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 1) }.rotationEffect(.degrees(5)).offset(x: 5, y: 5)
    }
    /// La largeur du tirage : un jour long (« Aujourd’hui ») le resserre, pour tenir entier à sa gauche.
    private var tirage: CGFloat { (last.map(day)?.count ?? 0) > 9 ? 48 : 60 }
    /// Le jour et le café s'écrivent à gauche du tirage : aucune lettre ne passe dessous. Le feutre ne descend pas sous 13 points.
    @ViewBuilder private func words(beside framed: Bool) -> some View {
        let lines: Int? = size.isAccessibilitySize ? nil : 2
        if let last {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(day(last)),").lineLimit(1).minimumScaleFactor(0.82).padding(.trailing, framed ? tirage - 4 : 0)
                Text(last.place.shortName).lineLimit(lines).minimumScaleFactor(0.87).padding(.trailing, framed ? tirage + 4 : 0)
            }
            .font(Annotation.font(16)).foregroundStyle(T.tomateText).multilineTextAlignment(.leading)
        } else {
            Text("Tes passages s’écriront ici.").font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
    }
    private var spoken: String { last.map { "Dernier passage\u{00A0}: \(day($0)), \($0.place.shortName)" } ?? "Tes passages s’écriront ici." }
    private func day(_ v: Passport.Visit) -> String { Livret.quand(v.day, now: Clock.now()) }

    /// Cinq trous et la marge.
    private struct Perfore: View {
        var body: some View {
            HStack(spacing: 7) {
                VStack(spacing: 0) { ForEach(0..<5, id: \.self) { _ in Circle().strokeBorder(T.cobalt, lineWidth: T.stroke).background(Circle().fill(T.crema)).frame(width: 9, height: 9).frame(maxHeight: .infinity) } }
                T.tomate.frame(width: 1)
            }
            .padding(.leading, 10).accessibilityHidden(true)
        }
    }
}

/// La planche : les deux derniers stickers collés, ou trois ronds à remplir.
private struct PlancheObjet: View {
    let count: Int
    let stickers: [Passport.Sticker]
    let wide: CGFloat
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    private static let blank = "Ta planche est vierge. Tamponne ton passeport dans un café pour coller ton premier sticker."

    var body: some View {
        let big = size.isAccessibilitySize
        Button { router.go("/fr/passport/planche/") } label: {
            VStack(alignment: .leading, spacing: T.s2) {
                HStack(alignment: .firstTextBaseline, spacing: T.s1) {
                    Text("Planche".poster).font(.custom("BowlbyOne-Regular", size: 19, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    if count > 0 { Text("\(count)").font(.custom("BowlbyOne-Regular", size: 15, relativeTo: .subheadline)) }
                }
                if stickers.isEmpty { if big { Text(Self.blank).font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) } else { holes } }
                else if big { HStack(spacing: T.s2) { glued } }
            }
            .foregroundStyle(T.espresso).padding(.horizontal, T.s3).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(hex: DesignTokens.praline)).overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 1) }
            // Plus grands que leur feuille : ils en débordent en bas et à droite, sans l'allonger.
            .overlay(alignment: .bottom) { if !big { HStack(spacing: -T.s2) { glued }.offset(x: stickers.count > 1 ? T.s1 : 0, y: 4) } }
        }
        .buttonStyle(ObjetPress())
        .accessibilityElement(children: .ignore).accessibilityLabel("Voir ma planche").accessibilityValue(count == 0 ? Self.blank : plural(count, "sticker obtenu", "stickers obtenus"))
        .accessibilityAddTraits(.isButton).accessibilityInputLabels(["Planche", "Voir ma planche"])
    }
    private var side: CGFloat { size.isAccessibilitySize ? 110 : min(88, wide / 2) }
    private var glued: some View { ForEach(stickers) { s in StickerView(art: s.art, id: s.id, side: side) } }
    private var holes: some View {
        HStack(spacing: T.s1) { ForEach(0..<3, id: \.self) { _ in EmptySlot(.round, tone: .praline).frame(maxWidth: 46, maxHeight: 46).aspectRatio(1, contentMode: .fit).frame(maxWidth: .infinity) } }.padding(.top, T.s1)
    }
}

// MARK: La pochette

/// La pochette Praline, sous un damier : les papiers qu'on sort de temps en temps. Son aplat descend jusqu'au bas de l'écran, derrière la barre.
struct Pochette: View {
    /// Moins de cinq cafés : on propose d'ajouter les visites d'avant.
    let few: Bool
    var body: some View {
        VStack(spacing: 0) {
            Checker()
            VStack(alignment: .leading, spacing: T.s3) {
                TapedTitle("Dans la pochette", tone: .praline)
                VStack(spacing: 0) {
                    PochetteRow(title: "Mes couronnes", detail: "Les cafés où tu as le plus de visites", screen: .crowns) { AmeArt.tasseCouronnee.image.resizable().scaledToFit().frame(width: 46, height: 46) }
                    PochetteRow(title: "Mon année en cafés", detail: "\(Cafe.calendar.component(.year, from: Clock.now())) racontée avec tes vrais chiffres", path: "/fr/passport/annee/") { Text(year).font(.custom("BowlbyOne-Regular", size: 21, relativeTo: .title3)).foregroundStyle(T.cobalt) }
                    PochetteRow(title: "Mon mois", detail: "Tes petites manies", path: "/fr/passport/mois/") { GrainView(.latte).frame(width: 50, height: 50) }
                    PochetteRow(title: "Mon document", detail: "Couverture et feuillet d’identité", path: "/fr/passport/document/") { Image(decorative: "Identity-member").resizable().scaledToFit().foregroundStyle(T.cobalt).frame(width: 46, height: 46) }
                    PochetteRow(title: "Mon portefeuille", detail: "Woffees, bons et relevé", path: "/fr/passport/portefeuille/", last: !few) { KitIcon(.bean, size: 32) }
                    if few { PochetteRow(title: "Ajouter des visites passées", path: "/fr/passport/remplir/", last: true) { KitIcon(.history, size: 30) } }
                }
            }
            .padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { ZStack { Color(hex: DesignTokens.praline); Trame(.grain, tone: .praline) } }
            .background(alignment: .bottom) { Color(hex: DesignTokens.praline).frame(height: 600).offset(y: 600).accessibilityHidden(true) }
        }
    }
    private var year: String { "’" + String(Cafe.calendar.component(.year, from: Clock.now()) % 100) }
}

private struct PochetteRow<Sign: View>: View {
    let title: String
    var detail: String?
    var path = ""
    /// Un écran de Moi, sans adresse sur le site.
    var screen: MeScreen?
    var last = false
    @ViewBuilder let sign: Sign
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button { if let screen { router.open(screen) } else { router.go(path) } } label: {
            HStack(spacing: T.s3) {
                if !size.isAccessibilitySize { sign.frame(width: 52).accessibilityHidden(true) }
                VStack(alignment: .leading, spacing: 2) {
                    if size.isAccessibilitySize { CarnetName(title) } // aucun mot coupé, « portefeuille » compris
                    else { Text(title.poster).font(.custom("BowlbyOne-Regular", size: 16, relativeTo: .headline)) }
                    if let detail { Text(detail).font(.footnote.weight(.semibold)) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if !size.isAccessibilitySize { KitIcon(.chevronRight, size: 16).foregroundStyle(T.cobalt) } // très grand texte : la largeur va aux mots
            }
            .foregroundStyle(T.espresso).padding(.vertical, T.s2).frame(minHeight: 66)
            .overlay(alignment: .bottom) { if !last { T.cobalt.frame(height: T.stroke) } }
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(detail ?? "").accessibilityAddTraits(.isButton)
    }
}
