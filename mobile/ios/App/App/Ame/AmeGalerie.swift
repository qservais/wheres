#if DEBUG
import SwiftUI

/// Une pièce du socle sur tout l'écran, en debug seulement : `-WCAme Papier` au lancement.
/// « Ecrans » montre toutes les pièces d'écran ; « Ecrans-titres », « Ecrans-boutons »… un groupe à la fois (`Part`), chacun tenant sur un écran : une capture ne défile pas.
/// « Affiche » : les noms les plus durs. « Chrome » : une vraie pile, pour l'essai du retour.
struct AmeGalerie: View {
    let piece: String

    var body: some View {
        Group {
            switch piece {
            case "Mouvement": AmeMouvementDemo()
            case "Papier": AmePapierDemo()
            case "Mascotte": AmeMascotteDemo()
            case "Gestes": AmeGestesDemo()
            case "Photo": AmePhotoDemo()
            case "Pictos": AmePictosDemo()
            case "Livret": AmeLivretDemo()
            case "Autocollant": AmeAutocollantDemo()
            case "Encre": AmeEncreDemo()
            case "Dessins": AmeDessinsDemo()
            case "Affiche": AmeAfficheDemo()
            case "Chrome": AmeChromeDemo()
            default: other
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(T.crema.ignoresSafeArea())
    }
    @ViewBuilder private var other: some View {
        let groups = AmeEcransDemo.Part.named(piece)
        if groups.isEmpty { Text(verbatim: "Pièce inconnue : \(piece)") } else { AmeEcransDemo(parts: groups) }
    }
}

// MARK: Dessins

/// Tous les dessins d'AmeArt. Un cadre Tomate vide : l'image manque au catalogue.
private struct AmeDessinsDemo: View {
    private let wide: [AmeArt] = [.repliCrema, .repliPraline, .liegeCarte]
    private var small: [AmeArt] { AmeArt.allCases.filter { !wide.contains($0) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s4) {
                SectionTitle(text: "Dessins")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: T.s2, alignment: .top)], spacing: T.s3) {
                    ForEach(small) { DessinCell(art: $0, height: 72) }
                }
                SideBySide(gap: T.s2) {
                    DessinCell(art: .liegeCarte)
                    VStack(spacing: T.s2) { DessinCell(art: .repliCrema); DessinCell(art: .repliPraline) }
                }
            }
            .padding(T.s4)
        }
        .foregroundStyle(T.cobalt)
    }
}

private struct DessinCell: View {
    let art: AmeArt
    /// La hauteur du dessin seul : un grand texte ne le réduit pas.
    var height: CGFloat?
    var body: some View {
        VStack(spacing: T.s1) {
            art.image.resizable().scaledToFit().padding(art == .wQuestion ? T.s2 : 0)
                .frame(maxWidth: .infinity).frame(height: height).background(art == .wQuestion ? T.cobalt : .clear)
                .border(art.uiImage == nil ? T.tomate : .clear, width: 2)
            Text(verbatim: art.rawValue).font(.footnote).lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

// MARK: Ecrans

/// Les pièces d'Ame/Ecrans, rangées par rôle.
private struct AmeEcransDemo: View {
    enum Part: String, CaseIterable {
        case titres, affiche, etats, nuit, panne, chrome, boutons, vides, pieces, compte
        /// « Ecrans » : toutes. « Ecrans-chrome » : celle-là.
        static func named(_ piece: String) -> [Part] { piece == "Ecrans" ? allCases : allCases.filter { "Ecrans-\($0.rawValue)" == piece } }
    }
    let parts: [Part]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s6) { ForEach(parts, id: \.self) { group($0) } }.padding(.vertical, T.s4)
        }
        .foregroundStyle(T.cobalt)
    }
    @ViewBuilder private func group(_ part: Part) -> some View {
        switch part {
        case .titres: EcransTitres()
        case .affiche: EcransAffiches()
        case .etats: SceneState(tone: .praline, title: "Rien ici", text: "Essaie un autre mot ou retire un filtre.", pose: .lookout, top: T.s4) { act("Tout effacer") }
        case .nuit: SceneState(tone: .cobalt, title: "Hors ligne", text: "Tes bons sont toujours à toi.", pose: .rain, top: T.s4) { act("Réessayer", on: .cobalt) }
        case .panne: EcransPanne()
        case .chrome: EcransChrome()
        case .boutons: EcransBoutons()
        case .vides: EcransVides()
        case .pieces: EcransPieces()
        case .compte: EcransCompte()
        }
    }
    private func act(_ title: String, on tone: Tone = .crema) -> some View { Button(title) {}.buttonStyle(ActStyle(main: true, on: tone)) }
}

/// Une bande par ton, bord à bord : une pièce se juge sur les cinq aplats.
private struct ToneBands<C: View>: View {
    @ViewBuilder let content: (Tone) -> C
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Tone.allCases, id: \.self) { tone in
                content(tone).padding(.horizontal, T.s4).padding(.vertical, T.s2).frame(maxWidth: .infinity, alignment: .leading).background(tone.ground)
            }
        }
    }
}

private struct EcransTitres: View {
    private let names = ["Grain", "Café Crème", "The Coffee Liège", "L’Épicerie du Quai"]
    private func name(_ tone: Tone) -> String { names[(Tone.allCases.firstIndex(of: tone) ?? 0) % names.count] }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            SectionTitle(text: "PosterFit").padding(.horizontal, T.s4)
            ToneBands { tone in PosterFit(name(tone), tone: tone, budget: 116) }
        }
    }
}

private struct EcransAffiches: View {
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            SectionTitle(text: "Affiche").padding(.horizontal, T.s4)
            Affiche(tone: .miel, title: "Mes bons", pose: .celebrate, top: T.s4) { line("Sur la couture, bord déchiré") }
            Affiche(tone: .cobalt, title: "Où es-tu\u{00A0}?", pose: .lookout, edge: .straight, top: T.s4) { line("Dans le disque, bord droit") }
            Affiche(tone: .praline, title: "À visiter", pose: .favorite, place: .beside, edge: .checker, top: T.s4) { line("À côté, damier") }
        }
    }
    private func line(_ text: String) -> some View { Text(verbatim: text).font(.body) }
}

/// Le Tomate, le ton de la panne, puis les deux affiches qui n'ont pas de grain.
private struct EcransPanne: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SceneState(tone: .tomate, title: "Ça coince", text: "Réessaie dans un moment.", pose: .maintenance, top: T.s4) {
                Button("Réessayer") {}.buttonStyle(ActStyle(main: true))
            }
            Affiche(tone: .tomate, title: "Panne", top: T.s4) { Text(verbatim: "Sans grain").font(.body) }
            Affiche(tone: .crema, title: "Réglages", edge: .checker, top: T.s4) { Text(verbatim: "Papier, damier").font(.body) }
        }
    }
}

private struct EcransChrome: View {
    @State private var p = 0.0
    @State private var kept = false

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            SectionTitle(text: "Haut d’écran").padding(.horizontal, T.s4)
            ToneBands { _ in HStack { BackPill(title: "Accueil", p: p) {}; Spacer(minLength: T.s2); actions } }
            Slider(value: $p) { Text("De la pastille au rond") }.tint(T.cobalt).padding(.horizontal, T.s4)
            SectionTitle(text: "NameTag").padding(.horizontal, T.s4)
            PhotoFallback(key: "grain").frame(height: 180)
                .overlay(alignment: .bottomLeading) { NameTag("Café Crème").padding(.horizontal, T.s4).offset(y: 14) }.padding(.bottom, T.s4)
        }
    }
    private var actions: some View {
        TopActions {
            Button { kept.toggle() } label: { icon(kept ? .bookmarkFilled : .bookmark) }.accessibilityLabel("À visiter")
            Button {} label: { icon(.profile) }.accessibilityLabel("Moi")
        }
    }
    private func icon(_ name: KitIcon.Name) -> some View { KitIcon(name, size: 24).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
}

private struct EcransBoutons: View {
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            SectionTitle(text: "ActStyle").padding(.horizontal, T.s4)
            ToneBands { tone in ToneButtons(tone: tone) }
        }
    }
}

private struct ToneButtons: View {
    let tone: Tone
    var body: some View {
        VStack(spacing: T.s2) {
            SideBySide {
                Button("Y aller") {}.buttonStyle(ActStyle(main: true, on: tone))
                Button("Tamponner") {}.buttonStyle(ActStyle(main: false, on: tone))
            }
            SideBySide {
                Button("Réessayer") {}.buttonStyle(ActStyle(main: true, busy: true, on: tone))
                Button("Inactif") {}.buttonStyle(ActStyle(main: true, on: tone)).disabled(true)
            }
        }
    }
}

private struct EcransVides: View {
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            SectionTitle(text: "EmptySlot").padding(.horizontal, T.s4)
            ToneBands { tone in
                HStack(spacing: T.s4) { EmptySlot(.rect, tone: tone).frame(width: 96, height: 56); EmptySlot(.round, tone: tone).frame(width: 56, height: 56) }
            }
            SceneState(tone: .crema, title: "Pas de café", text: "Dans une partie d’écran, sans aplat.", pose: .empty, compact: true) {
                Button("Réessayer") {}.buttonStyle(ActStyle(main: false))
            }
        }
    }
}

private struct EcransPieces: View {
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            VStack(alignment: .leading, spacing: T.s4) { InkTab("Mon compte"); IdentityPage(name: "Noé Fictif", initial: "N", number: "0042", since: "Mars 2026") }.padding(.horizontal, T.s4)
            TileMosaic(tiles)
        }
    }
    private var tiles: [Tile] {
        [
            Tile(tone: .miel, title: "Mes bons", count: 2, pose: .celebrate, big: true, act: {}),
            Tile(tone: .praline, title: "Mes amis", count: 5, pose: nil, big: false, act: {}),
            Tile(tone: .cobalt, title: "Journal", count: nil, pose: .checkIn, big: false, act: {}),
        ]
    }
}

private struct EcransCompte: View {
    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            SectionTitle(text: "BeanCount").padding(.horizontal, T.s4)
            ToneBands { tone in BeanCount(done: 9, of: 26, tone: tone) }
            SectionTitle(text: "CityCells").padding(.horizontal, T.s4)
            ToneBands { tone in CityCells(done: 12, of: 38, goal: 20, tone: tone) }
        }
    }
}

#Preview("Dessins") { AmeGalerie(piece: "Dessins") }
#Preview("Ecrans") { AmeGalerie(piece: "Ecrans") }
#endif
