import SwiftUI

/// « Ajouter un souvenir » : une ligne sous le ticket, repliée tant qu'on ne la touche pas. Dépliée, elle montre la boisson, la note et la photo.
/// Rien de tout cela n'est demandé : le ticket se range sans y passer. Un souvenir déjà noté se lit sur la ligne, même repliée.
struct Souvenir: View {
    let visit: String
    @ObservedObject var model: WriteModel
    @Binding var open: Bool
    /// « Une note », « Une photo » : la feuille d'écriture.
    let onWrite: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var size

    private var kept: Bool { !(model.facts[visit]?.drink ?? "").isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Button { Haptic.choice(); withAnimation(still ? Motion.touch : Motion.change) { open.toggle() } } label: {
                // Très grand texte : « Facultatif » passe sous le titre. Côte à côte, il lui prenait la ligne et l'un des deux finissait coupé.
                let big = size.isAccessibilitySize
                let state = Text(kept ? "Boisson notée" : "Facultatif").font(.subheadline).lineLimit(big ? nil : 1)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).id(kept).transition(.nextStep)
                HStack(spacing: T.s2) {
                    KitIcon(kept ? .check : .plus, size: 18, relativeTo: .body)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ajouter un souvenir").font(.body.bold()).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        if big { state }
                    }
                    Spacer(minLength: T.s2)
                    if !big { state }
                    KitIcon(.chevronDown, size: 16, relativeTo: .subheadline).rotationEffect(.degrees(open ? 180 : 0))
                }
                .frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Ajouter un souvenir").accessibilityValue((kept ? "Boisson notée, " : "Facultatif, ") + (open ? "déplié" : "replié"))
            .accessibilityHint("Boisson, note et photo")
            if open { DrinkPick(visit: visit, model: model, onWrite: onWrite).padding(.bottom, T.s2).transition(.unveil(.top)) }
        }
        .foregroundStyle(T.crema)
        .overlay(alignment: .top) { Rectangle().fill(T.crema).frame(height: 1).accessibilityHidden(true) } // un filet plein, comme une ligne de reçu
        .animation(still ? nil : Motion.change, value: kept)
    }
}

/// « Qu'as-tu pris ? », sous « Ajouter un souvenir » : une pastille, un toucher, et c'est envoyé. Facultatif, jamais réclamé. L'envoi est celui de la feuille
/// d'écriture (WriteModel) : ce qui n'est pas parti y reste en brouillon, la feuille le retrouve.
struct DrinkPick: View {
    let visit: String
    @ObservedObject var model: WriteModel
    /// « Une note », « Une photo » : la feuille d'écriture.
    let onWrite: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    @State private var picked: String?
    @State private var sending = false
    /// Ce qui s'est passé, sous les pastilles : c'est noté, ou ce qu'il faut faire.
    @State private var said: String?

    private var on: String? { picked ?? model.facts[visit]?.drink }

    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text("Qu’as-tu pris\u{00A0}?").font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) // « Facultatif » est dit par la ligne qui déplie
            if size.isAccessibilitySize { Flow { chips } } else {
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: T.s2) { chips }.padding(.horizontal, T.s4) }.padding(.horizontal, -T.s4)
            }
            if let said { Text(said).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true).transition(.unveil(.top)) }
            SideBySide(alignment: .center, gap: T.s5, stacked: 0) {
                link("Une note", .edit)
                link("Une photo", .camera)
            }
        }
        .foregroundStyle(T.crema)
    }

    private var chips: some View {
        ForEach(Boisson.all, id: \.key) { d in
            Button { pick(d.key) } label: { DrinkChip(label: d.label, on: on == d.key, busy: sending && on == d.key) }
                .buttonStyle(PressStyle()).disabled(sending)
                .accessibilityAddTraits(on == d.key ? .isSelected : [])
        }
    }
    private func link(_ text: String, _ icon: KitIcon.Name) -> some View {
        Button(action: onWrite) {
            HStack(spacing: T.s2) { KitIcon(icon, size: 20); Text(text).font(.subheadline.bold()) }.frame(minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityHint("Boisson, note et photo, facultatives")
    }

    private func pick(_ key: String) {
        guard !sending, on != key else { return }
        let before = picked
        Haptic.choice()
        picked = key; sending = true
        if said != nil { withAnimation(Motion.change) { said = nil } }
        Task {
            if model.facts[visit] == nil { _ = await model.load(visit) } // un passage tout neuf : l'app ne l'a pas encore lu
            var done = false
            if model.facts[visit] != nil {
                model.drafts.visits[visit, default: VisitDraft()].drink = key
                done = await model.save(visit)
            }
            sending = false
            if !done { picked = before }
            let text = done ? "C’est noté." : model.problem ?? "Pas enregistré. Réessaie."
            withAnimation(Motion.change) { said = text }
            if done || model.problem == nil { UIAccessibility.post(notification: .announcement, argument: text) } // un refus, le modèle l'a déjà dit
        }
    }
}

/// Une pastille sur le Cobalt : un filet Crème ; choisie, elle est pleine et cochée. Sa largeur suit le mot, jamais l'attente.
/// Choisie, l'aplat Crème la remplit depuis la gauche, bord net, le temps d'un appui ; animations réduites : un changement bref, sans trajet (`unveil`).
private struct DrinkChip: View {
    let label: String
    let on, busy: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: T.tap / 2, style: .circular) }
    var body: some View {
        HStack(spacing: 6) {
            if on { Group { if busy { GrainTurn(side: 16) } else { KitIcon(.check, size: 16, relativeTo: .subheadline) } }.transition(.identity) } // posée : l'aplat la découvre, elle ne fond pas
            Text(label).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
        }
        .foregroundStyle(on ? T.cobalt : T.crema).padding(.horizontal, T.s4).padding(.vertical, T.s1).frame(minHeight: T.tap)
        .background { if on { shape.fill(T.crema).transition(.unveil(.leading)) } }
        .overlay(shape.strokeBorder(T.crema, lineWidth: T.strokeBold)).contentShape(shape)
        .animation(still ? nil : Motion.touch, value: on) // animations réduites : pleine d'emblée, sa largeur ne glisse pas
    }
}
