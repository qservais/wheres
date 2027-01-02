import SwiftUI
import UIKit

// La tête de la fiche : l'affiche déchirée sur une photo. Le bandeau Cobalt mord sur le bas de la photo, le nom y prend toute la largeur ; ce que le
// détail apporte (rang, étiquette) se pose ensuite à cheval sur la déchirure, chacun à sa place : rien ne se décale.

struct FicheHero: View {
    let cafe: Cafe
    let detail: CafeDetail?
    let route: CafeRoute
    let photos: [FichePhoto]
    /// La hauteur que le nom peut prendre (HeroHeight.budget).
    let budget: CGFloat
    /// Ce qu'on voit de la photo, décidé une fois (HeroHeight).
    let height: CGFloat
    /// Où tombe la première photo dans cette hauteur (HeroHeight.focus).
    var focus: CGFloat = 0.5
    @ObservedObject var member: CafeMember
    let signedIn: Bool?
    @Binding var page: Int
    let space: Namespace.ID
    /// Cette tête a déjà été vue : au retour, ou quand la page remonte, rien ne se repose une seconde fois.
    let settled: Bool
    /// Ouvrir la photo de ce rang en grand.
    let look: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var size

    private var closed: Bool { cafe.status == "closed" }
    private var huge: Bool { size.isAccessibilitySize }
    private var labels: [String] { detail?.cafe.distinctions?.map(\.label).filter { !$0.isEmpty } ?? [] }
    /// L'étiquette sur la déchirure : la première distinction, si cette version sait la dessiner.
    private var tag: PhotoMark? {
        guard !huge, let first = detail?.cafe.distinctions?.first else { return nil }
        return PhotoMark(rawValue: first.kind ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            Galerie(photos: photos, name: cafe.shortName, key: cafe.slug, route: route, duo: closed, lead: focus, page: $page, space: space, look: look).frame(height: height)
            band.padding(.top, -HeroHeight.tear)
        }
        .overlay(alignment: .top) { marks }
    }

    // MARK: Ce qui passe la couture

    private var marks: some View {
        ZStack(alignment: .top) {
            if let tag {
                DistinctionTag(mark: tag, label: labels.first ?? tag.label).accessibilityElement(children: .ignore).accessibilityLabel(spoken)
                    .modifier(PaperDrop(delay: 0.62, done: settled))
                    .padding(.leading, 14).padding(.trailing, photos.count > 1 ? 72 : T.s4) // jamais sous le rang
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(y: height - 32)
            }
            if photos.count > 1 {
                CountTag(page: min(page, photos.count - 1), count: photos.count) { look(page) }
                    .modifier(PaperDrop(delay: 0.56, done: settled))
                    .padding(.trailing, T.s3).frame(maxWidth: .infinity, alignment: .trailing)
                    .offset(y: height - HeroHeight.tear - 30) // à cheval sur la couture, au-dessus du partage
            }
        }
    }
    private var spoken: String { "Distinctions : \(labels.joined(separator: ", "))" }

    // MARK: Le bandeau

    private var band: some View {
        VStack(alignment: .leading, spacing: 0) {
            if huge {
                HStack(spacing: 0) { Spacer(minLength: 0); commands }.accessibilitySortPriority(1)
            } else {
                HStack(spacing: T.s2) {
                    PlaceLine(branch: detail?.cafe.branch ?? cafe.branch, quartier: cafe.quartier, ink: T.crema).accessibilitySortPriority(2)
                    Spacer(minLength: 0)
                    commands.accessibilitySortPriority(1)
                }
                .frame(minHeight: 46)
                extras
            }
            name
                .frame(maxWidth: .infinity, alignment: .leading).accessibilitySortPriority(3)
        }
        .padding(.horizontal, T.s4).padding(.top, HeroHeight.tear).padding(.bottom, HeroHeight.foot)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { T.cobalt.torn(.top, depth: HeroHeight.tear, seed: TornEdge.seed(cafe.id)) }
        .accessibilityElement(children: .contain)
    }
    /// En très grand texte, un nom d'un seul mot reste un dessin, d'une marge à l'autre : il y est toujours plus grand qu'au fil du texte.
    /// Il est là avec le bandeau : on l'a lu sur la une, il ne se découvre pas une seconde fois. Découvert, il manquait le temps que la fiche se compose.
    @ViewBuilder private var name: some View {
        let said = detail?.cafe.shortName ?? cafe.shortName
        let title = PosterFit(said, tone: .cobalt, budget: written.isEmpty || huge ? budget : max(46, budget - 28), slams: false) // la ligne des distinctions prend sa part
        if huge, !said.contains(" ") { title.dynamicTypeSize(.large) } else { title }
    }
    /// Les distinctions que l'étiquette ne dit pas.
    private var written: [String] { tag == nil ? labels : Array(labels.dropFirst()) }
    @ViewBuilder private var extras: some View {
        if !written.isEmpty {
            DistinctionLine(labels: written, ink: T.miel, spoken: tag == nil ? spoken : nil).padding(.bottom, T.s2).accessibilitySortPriority(1.5)
        }
    }
    private var commands: some View {
        HStack(spacing: 0) {
            if !closed { LikeButton(cafe: cafe, member: member, ink: T.crema); KeepButton(cafe: cafe, member: member, ink: T.crema, signedIn: signedIn) } // fermé pour de bon : le partage seul
            ShareButton(cafe: cafe, ink: T.crema)
        }
        .padding(.trailing, -10) // le dessin s'aligne sur la marge, le doigt garde ses 44
    }
}

/// La distinction, collée de travers sur la déchirure, avec son dessin. Nouveau : papier Miel coupé droit ; institution : carton clair à double filet ;
/// chouchou : papier Praline cranté. Petit texte sur Praline : Espresso, le Cobalt n'y contraste pas assez.
private struct DistinctionTag: View {
    let mark: PhotoMark, label: String
    var body: some View {
        HStack(spacing: 7) {
            AmeArt.badge(mark).image.resizable().scaledToFit().frame(width: 26, height: 26)
            Text(label.poster).font(.fiche(mark == .institution ? 15 : 17)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(mark == .popular ? T.espresso : T.cobalt)
        .padding(.leading, mark == .institution ? 11 : T.s2).padding(.trailing, T.s3).padding(.vertical, mark == .new ? 5 : 7)
        .background { paper }
        .rotationEffect(.degrees(mark == .institution ? -3 : -4))
        .dynamicTypeSize(...DynamicTypeSize.xxLarge) // au-delà, elle couvrirait la photo ; très grand texte : elle s'écrit sous l'adresse
    }
    @ViewBuilder private var paper: some View {
        switch mark {
        case .new: T.miel
        case .popular: Notched().fill(T.praline)
        case .institution:
            T.paperHi.overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 1.5) }
                .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 1.5).padding(3.5) }
        }
    }
}

/// Un papier dont le bas est coupé aux ciseaux crantés.
private struct Notched: Shape {
    func path(in r: CGRect) -> Path {
        let n = max(4, Int((r.width / 8).rounded())), step = r.width / CGFloat(n), deep: CGFloat = 4
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - deep))
            for i in 0..<n {
                let x = r.maxX - CGFloat(i) * step
                p.addLine(to: CGPoint(x: x - step / 2, y: r.maxY))
                p.addLine(to: CGPoint(x: x - step, y: r.maxY - deep))
            }
            p.closeSubpath()
        }
    }
}

/// Les distinctions en toutes lettres. `spoken` nil : l'étiquette de la photo les a déjà dites.
struct DistinctionLine: View {
    let labels: [String], ink: Color, spoken: String?
    var body: some View {
        Text(labels.joined(separator: "\u{00A0}· ")).font(.subheadline.bold()).foregroundStyle(ink).fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(spoken ?? "").accessibilityHidden(spoken == nil)
    }
}

/// L'antenne et le quartier. Très grand texte : l'un sous l'autre, chacun sur sa largeur.
struct PlaceLine: View {
    let branch: String?, quartier: String?, ink: Color
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        // Le nom de l'adresse ne se coupe pas : quand il ne tient pas à côté du quartier, le quartier suffit, la rue se lit juste dessous.
        if branch != nil, quartier?.isEmpty == false, !size.isAccessibilitySize { ViewThatFits(in: .horizontal) { row(branch); row(nil) } } else { row(branch) }
    }
    private func row(_ branch: String?) -> some View {
        let area = quartier.flatMap { $0.isEmpty ? nil : $0 }, huge = size.isAccessibilitySize
        return SideBySide(alignment: .center, gap: 6, stacked: 0) {
            if let branch { Text(area == nil || huge ? branch : "\(branch) ·").lineLimit(huge ? nil : 1) }
            if let area {
                // Le quartier mène à ses cafés : une liste poussée sur la pile, d'où l'on revient à cette fiche.
                NavigationLink(value: Screen.list(ListFilter(quartier: area))) {
                    HStack(spacing: 4) {
                        Text(area).multilineTextAlignment(.leading).lineLimit(huge ? nil : 2)
                        KitIcon(.chevronRight, size: 14, relativeTo: .subheadline).accessibilityHidden(true)
                    }
                    .frame(minHeight: T.tap).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Quartier : \(area)").accessibilityHint("Affiche les cafés du quartier")
            }
        }
        .font(.subheadline.weight(.semibold)).foregroundStyle(ink).tint(ink)
    }
}

/// Le rang de la photo sur un papier posé à cheval sur la couture : il suit le doigt, et ouvre la galerie.
private struct CountTag: View {
    let page: Int, count: Int
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            MielTag(text: "\(page + 1)/\(count)", font: .fiche(17), tilt: -3).fixedSize().frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel("Voir les \(count) photos").accessibilityInputLabels(["Photos", "Voir les \(count) photos"])
    }
}

/// Le sticker du café partenaire : ses proportions et sa transparence, sans fond de remplacement.
struct PartnerSticker: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFit() } else { Color.clear } }
            .task(id: url) { image = await RemoteImage.load(url, side: 112) }
    }
}

// MARK: Cœur, signet, partage

struct LikeButton: View {
    let cafe: Cafe
    @ObservedObject var member: CafeMember
    let ink: Color
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Button { member.like(cafe) } label: {
            HStack(spacing: 5) {
                HeartMark(liked: member.liked, ink: ink)
                if let likes = member.likes, likes > 0 {
                    ZStack { Text("\(likes)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(ink).id(likes).transition(.inkRise) } // l'encre monte, bord net
                        .animation(still ? nil : Motion.change, value: likes).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                }
            }
            .padding(.horizontal, 10).frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel("J’aime").accessibilityValue(member.likes.map { $0 == 1 ? "1 cœur" : "\($0) cœurs" } ?? "")
        .accessibilityAddTraits(member.liked == true ? .isSelected : [])
    }
}

struct KeepButton: View {
    let cafe: Cafe
    @ObservedObject var member: CafeMember
    let ink: Color
    let signedIn: Bool?
    var body: some View {
        Button { member.keep(cafe) } label: { BookmarkMark(kept: member.favorite, ink: ink).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
            .buttonStyle(PressStyle())
            .accessibilityLabel("À visiter").accessibilityValue(member.favorite == true ? "Ajouté" : "").accessibilityHint(signedIn == false ? "Demande de te connecter" : "")
            .accessibilityAddTraits(member.favorite == true ? .isSelected : [])
    }
}

struct ShareButton: View {
    let cafe: Cafe
    let ink: Color
    var body: some View {
        Partager(cafe.url, .cafe(cafe)) {
            KitIcon(.share, size: 23).dynamicTypeSize(.large).foregroundStyle(ink).frame(width: T.tap, height: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityLabel("Partager")
    }
}

// MARK: L'en-tête compact

/// La photo est passée : le Cobalt monte jusqu'à l'heure, avec le nom et le signet. Les intercalaires viennent se coller dessous, d'un seul aplat.
struct CompactBand: View {
    let cafe: Cafe
    @ObservedObject var member: CafeMember
    let signedIn: Bool?

    var body: some View {
        HStack(spacing: T.s2) {
            title.frame(maxWidth: .infinity, alignment: .leading)
            if cafe.status == "closed" { ShareButton(cafe: cafe, ink: T.crema) } else { KeepButton(cafe: cafe, member: member, ink: T.crema, signedIn: signedIn) }
        }
        .padding(.leading, lead).padding(.trailing, 6)
        .frame(height: HeroHeight.bar).background(T.cobalt)
    }
    /// Un nom court tient sur une ligne ; plus long, il se réduit, puis passe à deux lignes. Il est déjà lu dans la page.
    private var title: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([19, 16, 13.7], id: \.self) { n in Text(cafe.shortName.poster).font(.custom("BowlbyOne-Regular", fixedSize: n)).lineLimit(1) }
            Text(cafe.shortName.poster).font(.custom("BowlbyOne-Regular", fixedSize: 14)).lineLimit(2).minimumScaleFactor(0.93)
        }
        .foregroundStyle(T.crema).dynamicTypeSize(.large).accessibilityHidden(true)
    }
    /// La place du bouton retour, par-dessus. Le bandeau ne se montre que la photo passée, et la pastille est alors toujours ronde (`topCompact`) :
    /// le nom se cale sur le rond, jamais sur la pastille longue, qui laissait un trou ou mordait dessus.
    private var lead: CGFloat { T.s4 + T.tap + 11 }
}
