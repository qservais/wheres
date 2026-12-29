import SwiftUI
import UIKit

// La tête de la fiche : l'affiche déchirée sur une photo. Le bandeau Cobalt mord sur le bas de la photo, le nom y prend toute la largeur ; ce que le
// détail apporte (tirage, étiquette, sticker) se pose ensuite à cheval sur la déchirure, chacun à sa place : rien ne se décale.

struct FicheHero: View {
    let cafe: Cafe
    let detail: CafeDetail?
    let route: CafeRoute
    let photos: [FichePhoto]
    /// Ce qu'on voit de la photo, décidé une fois (HeroHeight).
    let height: CGFloat
    /// Où tombe la première photo dans cette hauteur (HeroHeight.focus).
    var focus: CGFloat = 0.5
    @ObservedObject var member: CafeMember
    let signedIn: Bool?
    @Binding var page: Int
    let space: Namespace.ID
    /// Cette tête a déjà été vue : au retour, ou quand la page remonte, rien ne se repose ni ne claque une seconde fois.
    let settled: Bool
    /// Ouvrir la photo de ce rang en grand.
    let look: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var size

    private var closed: Bool { cafe.status == "closed" }
    private var huge: Bool { size.isAccessibilitySize }
    private var sticker: URL? { huge ? nil : detail?.stickerURL }
    private var labels: [String] { detail?.cafe.distinctions?.map(\.label).filter { !$0.isEmpty } ?? [] }
    /// L'étiquette sur la déchirure : la première distinction, si cette version sait la dessiner et si le sticker n'y est pas déjà.
    private var tag: PhotoMark? {
        guard !huge, sticker == nil, let first = detail?.cafe.distinctions?.first else { return nil }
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
                    .padding(.leading, 14).padding(.trailing, photos.count > 1 ? 122 : T.s4) // jamais sous le tirage
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(y: height - 38)
            }
            if let sticker {
                PartnerSticker(url: sticker).frame(width: 112, height: 112).rotationEffect(.degrees(-6))
                    .modifier(PaperDrop(delay: 0.62, done: settled))
                    .padding(.leading, 10).frame(maxWidth: .infinity, alignment: .leading)
                    .offset(y: height - 108)
                    .accessibilityHidden(true).allowsHitTesting(false)
            }
            if photos.count > 1, !huge {
                TapedPrint(photo: photos[1], key: cafe.slug, more: photos.count - 1) { look(1) }
                    .modifier(PaperDrop(delay: 0.56, done: settled))
                    .padding(.trailing, 20).frame(maxWidth: .infinity, alignment: .trailing)
                    .offset(y: height - 114) // le « +4 » reste au-dessus du partage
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
    @ViewBuilder private var name: some View {
        let said = detail?.cafe.shortName ?? cafe.shortName
        let title = PosterFit(said, tone: .cobalt, budget: Self.budget(cafe.shortName), slams: !settled)
        if huge, !said.contains(" ") { title.dynamicTypeSize(.large) } else { title }
    }
    /// Les distinctions que l'étiquette ne dit pas.
    @ViewBuilder private var extras: some View {
        let written = tag == nil ? labels : Array(labels.dropFirst())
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

    /// La hauteur du nom ne dépasse pas ce budget : une ligne de moins pour un seul mot.
    static func budget(_ name: String) -> CGFloat { name.contains(" ") ? 126 : HeroHeight.line }
    /// La hauteur que prendra le nom, pour décider de celle de la photo avant de rien dessiner.
    @MainActor static func room(_ name: String, width: CGFloat) -> CGFloat {
        let em: CGFloat = 100, font = UIFont(name: "BowlbyOne-Regular", size: em) ?? .systemFont(ofSize: em, weight: .black)
        let lines = PosterCut.lines(name, width: width, budget: budget(name), cap: 104) { ($0 as NSString).size(withAttributes: [.font: font]).width / em }
        return PosterCut.height(lines)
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
        let area = quartier.flatMap { $0.isEmpty ? nil : $0 }, huge = size.isAccessibilitySize
        SideBySide(alignment: .center, gap: 6, stacked: 0) {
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

/// Le deuxième cliché, scotché sur la couture : il dit qu'il y en a d'autres. Un raccourci de l'œil ; VoiceOver a la galerie.
private struct TapedPrint: View {
    let photo: FichePhoto, key: String, more: Int
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            PrintedPhoto(urls: photo.small, key: key, ratio: nil).taped(5).frame(width: 86, height: 108)
                .overlay(alignment: .bottomTrailing) { MielTag(text: "+\(more)", font: .fiche(17), tilt: -2).fixedSize().offset(x: 10, y: 12) }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).dynamicTypeSize(...DynamicTypeSize.xxLarge).accessibilityHidden(true)
    }
}

/// Le sticker du café partenaire : ses proportions et sa transparence, sans fond de remplacement.
private struct PartnerSticker: View {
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
    @ObservedObject var dock: Dock
    @State private var back = Previous.plain
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        HStack(spacing: T.s2) {
            title.frame(maxWidth: .infinity, alignment: .leading)
            if cafe.status == "closed" { ShareButton(cafe: cafe, ink: T.crema) } else { KeepButton(cafe: cafe, member: member, ink: T.crema, signedIn: signedIn) }
        }
        .padding(.leading, lead).padding(.trailing, 6)
        .frame(height: HeroHeight.bar).background(T.cobalt)
        .animation(still ? nil : Motion.morph, value: dock.collapsed)
        .onAppear { back = Previous.title(.shared) }
    }
    /// Un nom court tient sur une ligne ; plus long, il se réduit, puis passe à deux lignes. Il est déjà lu dans la page.
    private var title: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([19, 16, 13.7], id: \.self) { n in Text(cafe.shortName.poster).font(.custom("BowlbyOne-Regular", fixedSize: n)).lineLimit(1) }
            Text(cafe.shortName.poster).font(.custom("BowlbyOne-Regular", fixedSize: 14)).lineLimit(2).minimumScaleFactor(0.93)
        }
        .foregroundStyle(T.crema).dynamicTypeSize(.large).accessibilityHidden(true)
    }
    /// La place du bouton retour, par-dessus : ronde avec le grain, plus longue quand elle porte le nom de l'écran d'avant.
    private var lead: CGFloat {
        let round = dock.collapsed || size.isAccessibilitySize || UIScreen.main.bounds.width < 340
        guard !round else { return T.s4 + T.tap + 11 }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(size, .xxLarge)))
        let bold = UIFont.boldSystemFont(ofSize: UIFont.preferredFont(forTextStyle: .subheadline, compatibleWith: traits).pointSize)
        let wide = { (s: String) in (s as NSString).size(withAttributes: [.font: bold]).width }
        let name = wide(back) > 130 ? wide(Previous.plain) : wide(back)
        return T.s4 + 56 + name + 11
    }
}
