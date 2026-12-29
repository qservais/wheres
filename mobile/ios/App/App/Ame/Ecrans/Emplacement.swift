import SwiftUI

/// La place d'une chose qui n'est pas là : elle arrive, ou elle vient d'être retirée. Ses contours en pointillés, à sa vraie taille : rien ne saute.
/// Elle remplit le cadre que l'écran lui donne. Aucun scintillement.
struct EmptySlot: View {
    enum Form { case rect, round }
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
        }
    }
}

/// Une ligne de texte attendue : un aplat pâle à bords nets, à l'encre du papier. `height` : 26 pour un titre, 14 pour une phrase.
struct EmptyLine: View {
    let width: CGFloat
    let height: CGFloat
    let tone: Tone

    init(width: CGFloat, height: CGFloat = 14, tone: Tone = .crema) { self.width = width; self.height = height; self.tone = tone }

    var body: some View { tone.ink.opacity(0.22).frame(maxWidth: width).frame(height: height).accessibilityHidden(true) }
}
