import SwiftUI

// Les trois intercalaires de la fiche : des onglets de classeur sur une bande Cobalt. Celui qui est ouvert est plus haut, tient à sa page et porte un
// trait d'encre sous son mot ; les autres attendent un cran plus haut, un filet Cobalt continu sous eux. Chacun garde l'aplat de sa vue : Infos en Crema, Les prix en Miel, Journal en Praline.

extension FicheTab {
    var tone: Tone { switch self { case .infos: .crema; case .prix: .miel; case .journal: .praline } }
}

struct FicheTabs: View {
    let items: [(tab: FicheTab, label: String)]
    let on: FicheTab
    let pick: (FicheTab) -> Void
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var still
    /// La bande entière : c'est la place du doigt.
    private static let height: CGFloat = 56, open: CGFloat = 50, shut: CGFloat = 40

    var body: some View {
        Group { if size.isAccessibilitySize { column } else { strip } }
            .background(T.cobalt)
            .accessibilityElement(children: .contain).accessibilityLabel("Vues de la fiche")
    }

    private var strip: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(items, id: \.tab) { item in
                button(item) { flap(item, open: item.tab == on) }
            }
        }
        .padding(.horizontal, 12).frame(height: Self.height, alignment: .bottom)
        .animation(still ? nil : Motion.change, value: on)
    }
    private func flap(_ item: (tab: FicheTab, label: String), open: Bool) -> some View {
        Text(item.label.poster).font(.fiche(open ? 16 : 14.5))
            .lineLimit(1).minimumScaleFactor(0.6).dynamicTypeSize(...DynamicTypeSize.xxLarge)
            // La vue ouverte se signe d'un coup de feutre sous son mot : sur le Crema d'« Infos », la hauteur seule ne suffisait pas. Il se trace en
            // même temps que l'intercalaire monte, et s'efface de même ; le mot remonte d'autant, l'ensemble reste au milieu.
            .overlay(alignment: .bottom) {
                InkStroke().trim(from: 0, to: open ? 1 : 0).stroke(item.tab.tone.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(height: 5).padding(.horizontal, 5).offset(y: 3).accessibilityHidden(true)
            }
            .offset(y: open ? -2 : 0)
            .padding(.horizontal, 10).frame(maxWidth: .infinity)
            .frame(height: open ? Self.open : Self.shut)
            .background { TabShape().fill(item.tab.tone.ground) }
            .padding(.bottom, open ? 0 : 5)
            .frame(maxHeight: .infinity, alignment: .bottom)
    }

    /// Très grand texte : trois lignes entières, à la taille demandée. L'écran ne les épingle plus.
    private var column: some View {
        VStack(spacing: 4) {
            ForEach(items, id: \.tab) { item in
                button(item) {
                    HStack(spacing: T.s2) {
                        PosterText(text: item.label, font: .bar).frame(maxWidth: .infinity, alignment: .leading)
                        if item.tab == on { KitIcon(.check, size: 18).accessibilityHidden(true) }
                    }
                    .padding(.horizontal, T.s4).padding(.vertical, T.s2).frame(minHeight: T.rowH)
                    .background(item.tab.tone.ground)
                    .padding(.leading, item.tab == on ? 0 : T.s4)
                }
            }
        }
        .padding(.top, T.s2)
    }

    private func button<Face: View>(_ item: (tab: FicheTab, label: String), @ViewBuilder face: () -> Face) -> some View {
        Button { Haptic.choice(); pick(item.tab) } label: { face().foregroundStyle(item.tab.tone.ink).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(item.label).accessibilityAddTraits(item.tab == on ? .isSelected : [])
    }
}

/// Le trait d'encre sous le mot : un coup de feutre court, à peine bombé, qui part de la gauche.
private struct InkStroke: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.midY + 1))
            p.addCurve(to: CGPoint(x: r.maxX, y: r.midY - 0.5), control1: CGPoint(x: r.minX + r.width * 0.3, y: r.minY - 0.5), control2: CGPoint(x: r.minX + r.width * 0.7, y: r.maxY))
        }
    }
}

/// Un intercalaire : deux côtés penchés, un pied droit.
struct TabShape: Shape {
    var slant: CGFloat = 7
    func path(in r: CGRect) -> Path {
        Path { p in
            p.addLines([CGPoint(x: r.minX + slant, y: r.minY), CGPoint(x: r.maxX - slant, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
            p.closeSubpath()
        }
    }
}
