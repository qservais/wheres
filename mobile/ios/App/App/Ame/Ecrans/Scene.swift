import SwiftUI

// Un écran qui n'a rien à montrer reste un écran de la maison : un aplat, un titre qui le remplit, le grain, une phrase, une action.

/// La scène d'un état : vide, invité, hors ligne, panne, introuvable. Bord à bord, en tête d'une page sans marge ; la page défile autour.
/// La page prend `Tone.floor` en fond : une scène plus courte que l'écran se prolonge.
/// `compact` : dans une partie d'écran (fiche, panneau, feuille), sans aplat. `top` : comme `Affiche`, la place des commandes au-dessus du titre.
struct SceneState<Action: View>: View {
    let tone: Tone
    let title: String
    let text: String?
    let pose: GrainPose
    let compact: Bool
    let top: CGFloat
    let action: Action
    @Environment(\.dynamicTypeSize) private var type
    /// En très grand texte, le grain passe après la phrase et l'action : au-dessus, il poussait le bouton sous la barre.
    private var last: Bool { type.isAccessibilitySize }

    init(tone: Tone, title: String, text: String?, pose: GrainPose, compact: Bool = false, top: CGFloat = 72, @ViewBuilder action: () -> Action) {
        self.tone = tone; self.title = title; self.text = text; self.pose = pose; self.compact = compact; self.top = top; self.action = action()
    }

    var body: some View {
        if compact { SceneNote(title: title, text: text, pose: pose) { action } }
        else if tone == .cobalt { night } else { day }
    }

    /// L'aplat porte le titre et le grain, debout sur le bord déchiré. La phrase et l'action sont sur le papier.
    private var day: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                heading
                if !last { SceneGrain(pose: pose, share: 0.28, most: 262).padding(.top, T.s2) }
            }
            .padding(.bottom, last ? T.s5 : T.s2).frame(maxWidth: .infinity).background { ground.ignoresSafeArea(edges: .top) }
            words.foregroundStyle(T.cobalt).background(T.crema)
            if last { SceneGrain(pose: pose, share: 0.28, most: 262).padding(.bottom, T.s5) }
        }
    }
    @ViewBuilder private var ground: some View {
        if tone == .crema { T.crema } else { tone.ground.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(title))) }
    }

    /// Cobalt : le trait du grain s'y perdrait. Il a sa bande de papier, déchirée en haut et en bas.
    private var night: some View {
        VStack(spacing: 0) {
            heading.padding(.bottom, last ? 0 : T.s5)
            if !last { strip }
            words.foregroundStyle(T.crema)
            if last { strip.padding(.bottom, T.s5) }
        }
        .background { T.cobalt.ignoresSafeArea() }
    }

    private var strip: some View {
        SceneGrain(pose: pose, share: 0.36, most: 306).padding(.vertical, T.s2).frame(maxWidth: .infinity)
            .background { T.crema.clipShape(TornEdge(.vertical, depth: 10, seed: TornEdge.seed(title))) }
    }

    private var heading: some View {
        PosterFit(title, tone: tone, cap: 66).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4).padding(.top, top)
    }

    private var words: some View {
        SceneWords(text: text) { action }.padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s6)
    }
}

extension Tone {
    /// Le fond de la page sous une scène : le Cobalt va jusqu'en bas, les autres aplats laissent la place au papier.
    var floor: Color { self == .cobalt ? T.cobalt : T.crema }
}

/// La même chose sans aplat, dans une partie d'écran : le grain s'il y en a un, un titre qui tient la largeur, la phrase, l'action.
struct SceneNote<Action: View>: View {
    let title: String
    let text: String?
    var pose: GrainPose?
    @ViewBuilder let action: Action
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if let pose { SceneMove(pose: pose).frame(width: side, height: side).frame(maxWidth: .infinity) }
            PosterFit(title, cap: 40, slams: false).frame(maxWidth: .infinity, alignment: .leading).unveil() // le claquement est au titre de l'écran
            SceneWords(text: text) { action }.foregroundStyle(T.cobalt)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4)
    }
    private var side: CGFloat { type.isAccessibilitySize ? 72 : 132 } // en très grand texte, la place va aux mots
}

private struct SceneWords<Action: View>: View {
    let text: String?
    @ViewBuilder let action: Action
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            if let text { Text(text).font(.body).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
            if Action.self != EmptyView.self { VStack(spacing: T.s3) { action } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Le grain d'une scène, à la mesure de l'écran : sur un petit iPhone, l'action reste au-dessus de la barre.
private struct SceneGrain: View {
    let pose: GrainPose
    let share: CGFloat
    let most: CGFloat
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let side = type.isAccessibilitySize ? 104 : min(most, UIScreen.main.bounds.height * share)
        SceneMove(pose: pose).frame(width: side, height: side)
    }
}

/// Une pose qui a son geste dans le kit le fait une fois, quand on la voit (M12). Les autres restent telles quelles.
private struct SceneMove: View {
    let pose: GrainPose
    @State private var seen = false
    private var move: GrainMove? { GrainMove.allCases.first { $0 != .walk && $0.rest == pose } }
    var body: some View {
        Group { if let move { GrainPlayer(move, playing: seen) } else { GrainView(pose) } }
            .task { // après le titre : une chose à la fois
                try? await Task.sleep(nanoseconds: 700_000_000)
                if !Task.isCancelled { seen = true }
            }
    }
}

#if DEBUG
#Preview("Scènes") {
    ScrollView {
        VStack(spacing: 0) {
            SceneState(tone: .cobalt, title: "Pas de réseau", text: "Tes bons sont toujours à toi. Active le Wi-Fi ou les données mobiles, puis réessaie.", pose: .rain) { RetryButton(main: true, tone: .cobalt) {} }
            SceneState(tone: .tomate, title: "Le service ne répond pas", text: "Réessaie dans un moment.", pose: .maintenance) { RetryButton(main: true) {} }
            SceneState(tone: .praline, title: "Rien de prévu", text: "Touche le signet d’un café\u{00A0}: il t’attend ici, avec ses horaires.", pose: .lookout) { RetryButton(main: true) {} }
        }
    }
    .background(T.crema.ignoresSafeArea())
}
#endif
