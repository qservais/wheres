import SwiftUI

/// Un aplat de la mosaïque : où l'on va, et combien y attendent. `count` nil ou zéro : aucun nombre n'est écrit.
struct Tile {
    let tone: Tone
    let title: String
    let count: Int?
    let pose: GrainPose?
    /// Un picto du kit à la place du grain, sur un petit aplat : une mosaïque n'a qu'une mascotte, celle du grand.
    let kit: KitIcon.Name?
    let big: Bool
    let act: () -> Void

    init(tone: Tone, title: String, count: Int? = nil, pose: GrainPose? = nil, kit: KitIcon.Name? = nil, big: Bool = false, act: @escaping () -> Void) {
        self.tone = tone; self.title = title; self.count = count.flatMap { $0 > 0 ? $0 : nil }; self.pose = pose; self.kit = kit; self.big = big; self.act = act
    }
}

/// Des aplats qui se touchent, sans gouttière ni carte : un grand, et deux petits l'un sur l'autre à côté. Bord à bord : à poser hors des marges.
/// Ils se découvrent l'un après l'autre à la première vue (M8). En très grand texte : une ligne pleine par aplat, sans dessin.
struct TileMosaic: View {
    let tiles: [Tile]
    @State private var seen = false
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    init(_ tiles: [Tile]) { self.tiles = tiles }

    var body: some View {
        let stacked = type.isAccessibilitySize
        TileRows(stacked: stacked) {
            ForEach(tiles.indices, id: \.self) { n in
                TileButton(tile: tiles[n], stacked: stacked)
                    .modifier(Unveil(p: seen || still ? 1 : 0))
                    .animation(still ? nil : Motion.unveil.delay(0.045 * Double(min(n, 7))), value: seen)
                    .layoutValue(key: TileBig.self, value: tiles[n].big)
            }
        }
        .onSight(0.3) { if $0 { seen = true } }
    }
}

private struct TileBig: LayoutValueKey { static let defaultValue = false }

/// Un grand aplat prend trois cinquièmes de la largeur, et les deux petits qui le suivent se partagent le reste. Deux petits seuls vont côte à côte.
private struct TileRows: Layout {
    let stacked: Bool
    private static let small: CGFloat = 107, line: CGFloat = 72

    private func frames(_ views: Subviews, _ width: CGFloat) -> [CGRect] {
        var out: [CGRect] = [], y: CGFloat = 0, n = 0
        func tall(_ i: Int, _ w: CGFloat, _ least: CGFloat) -> CGFloat { max(least, views[i].sizeThatFits(ProposedViewSize(width: w, height: nil)).height.rounded(.up)) }
        while n < views.count {
            if stacked {
                let h = tall(n, width, Self.line)
                out.append(CGRect(x: 0, y: y, width: width, height: h)); y += h; n += 1
                continue
            }
            let big = views[n][TileBig.self], room = big ? 2 : 1
            var beside: [Int] = []
            while beside.count < room, n + beside.count + 1 < views.count, !views[n + beside.count + 1][TileBig.self] { beside.append(n + beside.count + 1) }
            let first = beside.isEmpty ? width : (width * (big ? 0.6 : 0.5)).rounded(), rest = width - first
            var sides = beside.map { tall($0, rest, Self.small) }
            let h = max(tall(n, first, big ? Self.small * 2 : Self.small), sides.reduce(0, +))
            let spare = (h - sides.reduce(0, +)) / CGFloat(max(1, sides.count))
            sides = sides.map { $0 + spare }
            out.append(CGRect(x: 0, y: y, width: first, height: h))
            var top = y
            for side in sides { out.append(CGRect(x: first, y: top, width: rest, height: side)); top += side }
            y += h; n += 1 + beside.count
        }
        return out
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 393, height: 0)).width
        return CGSize(width: width, height: frames(subviews, width).map(\.maxY).max() ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, f) in zip(subviews, frames(subviews, b.width)) { view.place(at: CGPoint(x: b.minX + f.minX, y: b.minY + f.minY), proposal: ProposedViewSize(f.size)) }
    }
}

private struct TileButton: View {
    let tile: Tile
    let stacked: Bool

    var body: some View {
        Button(action: tile.act) {
            Group {
                if stacked { TileLine(tile: tile) } else if tile.big { TileBigFace(tile: tile) } else { TileSmallFace(tile: tile) }
            }
            .background(tile.paper)
        }
        .buttonStyle(TilePress(ink: tile.tone.title))
        .accessibilityElement(children: .ignore).accessibilityLabel(tile.title).accessibilityValue(tile.count.map { "\($0)" } ?? "").accessibilityAddTraits(.isButton)
        .accessibilityAction { tile.act() }
    }
}

private extension Tile {
    /// Sur la page Crema, un aplat Crema ne se verrait pas : il prend le papier clair.
    var paper: Color { tone == .crema ? T.paperHi : tone.ground }
    var countInk: Color {
        switch tone {
        case .cobalt: T.miel
        case .miel, .tomate: T.espresso
        case .crema, .praline: T.cobalt
        }
    }
}

/// Le nombre énorme en haut, le nom en bas, le grain à droite : il prend ce que le nombre lui laisse, et ne touche ni l'un ni l'autre.
private struct TileBigFace: View {
    let tile: Tile
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: T.s1) {
                if let count = tile.count { TileCount(count: count, size: 92).foregroundStyle(tile.countInk).padding(.top, 18) }
                if let pose = tile.pose {
                    TilePose(pose: pose, side: 150, onCobalt: tile.tone == .cobalt).frame(maxWidth: .infinity, alignment: .topTrailing)
                        .padding(.top, 14).padding(.trailing, -22).padding(.bottom, -T.s2) // il dépasse un peu du bord ; ses pieds vont jusqu'aux capitales
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 0)
            TileTitle(text: tile.title, size: 26).foregroundStyle(tile.tone.title).padding(.bottom, 10).layoutPriority(1)
        }
        .padding(.horizontal, T.s4).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle()).clipped()
    }
}

/// Le nom en haut, le grain debout dessous ; un nombre, s'il y en a un, en bas à gauche.
private struct TileSmallFace: View {
    let tile: Tile
    private var apart: Bool { tile.tone == .cobalt || tile.count != nil }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TileTitle(text: tile.title, size: 18).foregroundStyle(tile.tone.title).padding(.top, 5).layoutPriority(1)
            // Sous la ligne de base, la police garde 8 pt vides : le grain les prend.
            Group { if let pose = tile.pose, !apart { standing(pose) } else { foot } }.padding(.top, -T.s2)
        }
        .padding(.leading, 14).padding(.trailing, T.s3).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle()).clipped()
    }
    private func standing(_ pose: GrainPose) -> some View {
        GrainView(pose).frame(minHeight: 60, idealHeight: 84, maxHeight: 92).padding(.bottom, -3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
    private var foot: some View {
        HStack(alignment: .bottom, spacing: T.s1) {
            if let count = tile.count { TileCount(count: count, size: 38).foregroundStyle(tile.countInk).padding(.bottom, T.s3) }
            Spacer(minLength: 0)
            if let pose = tile.pose {
                TilePose(pose: pose, side: 72, onCobalt: tile.tone == .cobalt).padding(.bottom, T.s2).padding(.trailing, tile.tone == .cobalt ? -20 : -T.s3)
                    .layoutPriority(1)
            } else if let kit = tile.kit {
                KitIcon(kit, size: 44).dynamicTypeSize(.large).foregroundStyle(tile.countInk).padding(.bottom, T.s3).padding(.trailing, T.s1) // entier dans l'aplat, sans rond autour
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

/// Très grand texte : le nom, puis le nombre. Rien d'autre.
private struct TileLine: View {
    let tile: Tile
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PosterText(text: tile.title, font: .section).foregroundStyle(tile.tone.title)
            if let count = tile.count { PosterText(text: "\(count)", font: .lead).foregroundStyle(tile.countInk) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Un nom entier : une ligne par mot au plus, et il se réduit plutôt que de couper « Classement ».
private struct TileTitle: View {
    let text: String
    @ScaledMetric private var points: CGFloat
    init(text: String, size: CGFloat) { self.text = text; _points = ScaledMetric(wrappedValue: size, relativeTo: .title3) }
    var body: some View {
        Text(text.poster).font(.custom("BowlbyOne-Regular", fixedSize: points)).multilineTextAlignment(.leading)
            .lineLimit(max(1, text.split(separator: " ").count)).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true)
    }
}

/// Un nombre serré sur ses chiffres : la ligne de Bowlby One fait deux fois leur hauteur.
private struct TileCount: View {
    let count: Int
    let size: CGFloat
    var body: some View {
        let fit = count > 99 ? size * 0.6 : count > 9 ? size * 0.85 : size
        Text("\(count)").font(.custom("BowlbyOne-Regular", fixedSize: fit)).fixedSize().offset(y: fit * 0.04).frame(height: size * 0.76, alignment: .center)
    }
}

/// `side` : sa plus grande taille. Le grain prend la couleur de l'aplat. Sur le Cobalt son trait se perdrait : il est dans un disque Miel.
private struct TilePose: View {
    let pose: GrainPose
    let side: CGFloat
    let onCobalt: Bool
    var body: some View {
        GrainView(pose).frame(maxWidth: side, maxHeight: side).background { if onCobalt { Circle().fill(T.miel).padding(1) } }
    }
}

/// Sous le doigt, l'aplat s'encre. Il ne se resserre pas : la page paraîtrait entre deux aplats.
private struct TilePress: ButtonStyle {
    let ink: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.overlay { ink.opacity(configuration.isPressed ? 0.14 : 0).allowsHitTesting(false) }.animation(Motion.touch, value: configuration.isPressed)
    }
}
