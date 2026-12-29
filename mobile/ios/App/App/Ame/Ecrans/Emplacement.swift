import SwiftUI

/// La place d'une chose qui n'est pas là : elle arrive, ou elle vient d'être retirée. Ses contours en pointillés, à sa vraie taille : rien ne saute.
/// Elle remplit le cadre que l'écran lui donne. Aucun scintillement.
struct EmptySlot: View {
    /// `oval` : la boîte d'un sticker qui n'est pas carré, large ou debout comme lui.
    enum Form { case rect, round, oval }
    let form: Form
    let tone: Tone
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ form: Form, tone: Tone = .crema) { self.form = form; self.tone = tone }

    var body: some View {
        outline.foregroundStyle(tone.ink.opacity(contrast == .increased ? 1 : tone == .praline ? 0.55 : 0.7))
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    @ViewBuilder private var outline: some View {
        let dashes = StrokeStyle(lineWidth: 2, dash: [6, 5])
        switch form {
        case .rect: Rectangle().strokeBorder(style: dashes)
        case .round: Circle().strokeBorder(style: dashes)
        case .oval: Ellipse().strokeBorder(style: dashes)
        }
    }
}

/// Une ligne de texte attendue : son contour en pointillés, à l'encre du papier, comme `EmptySlot`. Jamais un aplat : une barre pleine faisait un
/// squelette gris sur Crema et ocre sur Miel, deux couleurs hors palette. `height` : 26 pour un titre, 14 pour une phrase, qui n'est alors qu'un trait.
struct EmptyLine: View {
    let width: CGFloat
    let height: CGFloat
    let tone: Tone

    init(width: CGFloat, height: CGFloat = 14, tone: Tone = .crema) { self.width = width; self.height = height; self.tone = tone }

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let dashes = StrokeStyle(lineWidth: 2, dash: [6, 5])
        return Group { if height < 20 { Midline().stroke(style: dashes) } else { Rectangle().strokeBorder(style: dashes) } }
            .foregroundStyle(tone.ink.opacity(contrast == .increased ? 1 : tone == .praline ? 0.55 : 0.7))
            .frame(maxWidth: width).frame(height: height).accessibilityHidden(true)
    }
    private struct Midline: Shape {
        func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } }
    }
}
