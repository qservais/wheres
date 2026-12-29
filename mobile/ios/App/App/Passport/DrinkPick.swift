import SwiftUI

/// « Qu'as-tu pris ? », sous le ticket posé : une pastille, un toucher, et c'est envoyé. Facultatif, jamais réclamé. L'envoi est celui de la feuille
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
            SideBySide(alignment: .firstTextBaseline, gap: T.s2, stacked: 0) {
                Text("Qu’as-tu pris\u{00A0}?").font(.body.bold())
                Text("Facultatif").font(.subheadline)
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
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
private struct DrinkChip: View {
    let label: String
    let on, busy: Bool
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: T.tap / 2, style: .circular) }
    var body: some View {
        HStack(spacing: 6) {
            if on { if busy { GrainTurn(side: 16) } else { KitIcon(.check, size: 16, relativeTo: .subheadline) } }
            Text(label).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
        }
        .foregroundStyle(on ? T.cobalt : T.crema).padding(.horizontal, T.s4).padding(.vertical, T.s1).frame(minHeight: T.tap)
        .background { if on { shape.fill(T.crema) } }
        .overlay(shape.strokeBorder(T.crema, lineWidth: T.strokeBold)).contentShape(shape)
    }
}
