import SwiftUI

// Où sinon : les cafés d'à côté en collage, ceux du même esprit en vis-à-vis, puis le pied de la fiche.

typealias Voisin = (cafe: Cafe, place: String)

/// Toucher un voisin ouvre sa fiche. VoiceOver l'entend d'une phrase : nom, quartier, distance ou point commun, état.
private struct VoisinLink<Face: View>: View {
    let next: Voisin
    let status: OpenStatus
    @ViewBuilder let face: Face
    var body: some View {
        let cafe = next.cafe
        NavigationLink(value: Screen.cafe(cafe.route)) { face.contentShape(Rectangle()) }
            .buttonStyle(PressStyle())
            .simultaneousGesture(TapGesture().onEnded { Perf.mark("tap \(cafe.slug)") })
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel(spoken)
    }
    private var spoken: String {
        let cafe = next.cafe, said: [String?] = [cafe.shortName, cafe.branch, cafe.quartier, next.place, status.spoken]
        return said.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// « Juste à côté » : des photos de tailles inégales, posées en escalier, le nom et la distance collés dessus.
struct NearCollage: View {
    let cafes: [Voisin]
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            TapedTitle("Juste à côté", tilt: -2).padding(.horizontal, T.s4)
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: T.s5) { ForEach(cafes, id: \.cafe.id) { flat($0) } }.padding(.horizontal, T.s4)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: T.s4) {
                        ForEach(Array(cafes.enumerated()), id: \.element.cafe.id) { i, next in piece(i, next) }
                    }
                    .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s2)
                }
            }
        }
    }
    /// `words` : la largeur du nom et de l'état. La deuxième photo sort de l'écran à droite ; ses mots s'arrêtent à la marge.
    private static func cut(_ i: Int) -> (w: CGFloat, h: CGFloat, down: CGFloat, words: CGFloat) { i == 0 ? (212, 228, 0, 212) : i % 2 == 1 ? (170, 176, 34, 130) : (148, 176, 10, 148) }

    private func piece(_ i: Int, _ next: Voisin) -> some View {
        let cut = Self.cut(i), status = next.cafe.status(at: Clock.now())
        return VoisinLink(next: next, status: status) {
            VStack(alignment: .leading, spacing: 0) {
                PrintedPhoto(next.cafe.photo, key: next.cafe.slug, width: 640, ratio: nil).source(of: next.cafe.route)
                    .frame(width: cut.w, height: cut.h)
                    .overlay(alignment: i % 2 == 1 ? .topLeading : .topTrailing) { if !next.place.isEmpty { MielTag(text: next.place).offset(x: i % 2 == 1 ? -6 : 6, y: 12) } } // la deuxième photo sort de l’écran à droite : sa distance se tient du côté qu’on voit
                    .overlay(alignment: .bottomLeading) { NameTag(next.cafe.shortName, size: i == 0 ? 21 : 17).frame(maxWidth: cut.words - 6, alignment: .leading).offset(y: 10) }
                OpenLine(status: status, font: .footnote, stacked: true).padding(.top, 18).frame(width: cut.words, alignment: .leading)
            }
        }
        .padding(.top, cut.down)
    }
    private func flat(_ next: Voisin) -> some View {
        let status = next.cafe.status(at: Clock.now())
        return VoisinLink(next: next, status: status) {
            VStack(alignment: .leading, spacing: T.s2) {
                PrintedPhoto(next.cafe.photo, key: next.cafe.slug, width: 640, ratio: 0.8).source(of: next.cafe.route)
                NameTag(next.cafe.shortName)
                if !next.place.isEmpty { MielTag(text: next.place) }
                OpenLine(status: status, font: .body, stacked: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// « Dans le même esprit » : deux cafés en vis-à-vis, la photo d'un côté puis de l'autre, avec ce qu'ils ont en commun.
struct SpiritPair: View {
    let cafes: [Voisin]
    @State private var all = false
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            TapedTitle("Dans le même esprit", tilt: 1.5)
            ForEach(Array(cafes.prefix(all ? cafes.count : 2).enumerated()), id: \.element.cafe.id) { i, next in row(next, mirrored: i % 2 == 1) }
            if cafes.count > 2, !all { Button(cafes.count == 3 ? "Voir l’autre café" : "Voir les \(cafes.count - 2) autres cafés") { all = true }.buttonStyle(ActStyle()) }
        }
        .padding(.horizontal, T.s4)
    }
    private func row(_ next: Voisin, mirrored: Bool) -> some View {
        let status = next.cafe.status(at: Clock.now()), huge = size.isAccessibilitySize
        return VoisinLink(next: next, status: status) {
            SideBySide(alignment: .center, gap: T.s4) {
                if !mirrored || huge { photo(next) }
                words(next, status).frame(maxWidth: .infinity, alignment: .leading)
                if mirrored, !huge { photo(next) }
            }
        }
    }
    private func photo(_ next: Voisin) -> some View {
        PrintedPhoto(next.cafe.photo, key: next.cafe.slug, width: 480, ratio: nil).source(of: next.cafe.route).frame(width: 148, height: 184)
    }
    private func words(_ next: Voisin, _ status: OpenStatus) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PosterFit(next.cafe.shortName, cap: size.isAccessibilitySize ? 48 : 30, slams: false) // des lignes serrées, comme sur la Carte : l’interligne de la police les éparpillait
            if !next.place.isEmpty { MielTag(text: next.place) }
            OpenLine(status: status, font: .footnote, stacked: true)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Le pied de la fiche : un damier, l'aplat Cobalt et le grain qui dit au revoir. Décoratif.
struct FicheFoot: View {
    @Environment(\.dynamicTypeSize) private var size
    /// « Peut-être » ne se coupe pas à son trait d’union. En grand texte, PosterText ne coupe déjà qu’aux espaces.
    private var words: String { size > .xLarge ? "Le prochain café est peut-être tout près." : "Le prochain\ncafé est\npeut-être\ntout près." }
    var body: some View {
        VStack(spacing: 0) {
            Checker(side: 8)
            SideBySide(alignment: .center, gap: T.s4, stacked: T.s5) {
                card
                Group {
                    if size > .xLarge { PosterText(text: words, font: .fiche(20, .title3)).foregroundStyle(T.crema) }
                    else { PosterFit(words, tone: .cobalt, cap: 22, lines: 1...4, slams: false) } // PosterText ne serre pas des lignes imposées
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s5)
        }
        .background(alignment: .top) { T.cobalt.padding(.top, 8).padding(.bottom, -900) } // jusque sous la barre basse, et sous le doigt qui tire trop loin
        .accessibilityHidden(true)
    }
    private var card: some View {
        GrainView(.welcome).frame(width: 140, height: 140)
            .overlay { Text("À bientôt\u{00A0}!".poster).font(.custom("BowlbyOne-Regular", fixedSize: 13)).foregroundStyle(T.cobalt).rotationEffect(.degrees(-2)).offset(y: 23) } // sur la pancarte du grain
            .padding(7).background(T.crema).rotationEffect(.degrees(size.isAccessibilitySize ? 0 : -3))
    }
}
