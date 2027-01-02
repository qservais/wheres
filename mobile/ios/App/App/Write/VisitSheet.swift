import SwiftUI

/// Corriger un passage : sa date s'il n'est pas confirmé, sa boisson, sa note, sa photo ; ou le supprimer.
struct VisitSheet: View {
    let id: String
    @ObservedObject var model: WriteModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var state = Loading.waiting
    @State private var asking = false
    private enum Loading: String { case waiting, ready, absent, failed }

    var body: some View {
        let f = model.facts[id], draft = model.drafts.visits[id] ?? VisitDraft()
        WriteFrame(title: f.map { $0.drink.isEmpty && $0.note == nil && $0.photo == nil } == true ? "Compléter" : "Corriger", detail: f?.spot.name, pose: nil, step: f != nil ? "passage" : state.rawValue) {
            if let f { VStack(alignment: .leading, spacing: T.s5) { form(f, draft) }.transition(.nextStep) } else {
                switch state {
                case .waiting, .ready: FormWaiting(label: "Chargement du passage", walks: true).transition(.nextStep)
                case .absent: StateMessage(title: "Passage introuvable", text: "Il n’est plus dans ton journal.", pose: .empty) { EmptyView() }.padding(.horizontal, -T.s4).transition(.nextStep)
                case .failed: Unavailable { Task { await load() } }.padding(.horizontal, -T.s4).transition(.nextStep)
                }
            }
        } foot: {
            if let f { SendButton(title: "Enregistrer", busy: model.busy, enabled: !draft.steps(from: f).isEmpty) { Task { if await model.save(id) { done("C’est enregistré dans ton journal.") } } } }
        }
        .task { await load() }
        .alert("Supprimer ce passage\u{00A0}?", isPresented: $asking) {
            Button("Supprimer", role: .destructive) { Task { if await model.erase(visit: id) { done("Passage supprimé.") } } }
            Button("Garder", role: .cancel) {}
        } message: { Text("Son tampon, sa note, sa photo et ses woffees partent avec. Pas de retour en arrière.") }
    }
    private func done(_ said: String) { dismiss(); router.say(said) }
    private func load() async {
        state = .waiting
        switch await model.load(id) { case .here: state = .ready; case .absent: state = .absent; case .unknown: state = .failed }
    }
    private func put(_ change: (inout VisitDraft) -> Void) { var d = model.drafts.visits[id] ?? VisitDraft(); change(&d); model.drafts.visits[id] = d }

    @ViewBuilder private func form(_ f: VisitFacts, _ d: VisitDraft) -> some View {
        WritePart(title: "Date", hint: f.confirmed ? "Passage confirmé sur place\u{00A0}: sa date ne change pas." : nil) {
            if f.confirmed { Text(Jour.full(f.day)).font(.body).foregroundStyle(T.cobalt) } else {
                DayPick(label: d.day == nil ? Jour.full(f.day) : "Nouvelle date", day: Binding(get: { d.day ?? "" }, set: { v in put { $0.day = v.isEmpty ? nil : v } }), from: "2000-01-01", to: Heure.key(Clock.now(), in: AppRouter.shared.store.cafes.first { $0.id == f.spot.id }?.calendar ?? Cafe.calendar), start: f.day.map { $0.count == 7 ? $0 + "-01" : $0 })
            }
        }
        WritePart(title: "Qu’as-tu pris\u{00A0}?", optional: true) {
            Pills(items: Boisson.all.map { ($0.key, $0.label) }, on: Binding(get: { d.drink ?? f.drink }, set: { v in put { $0.drink = v == f.drink ? nil : v } }), clears: true)
        }
        WritePart(title: "Ta note", hint: f.note == nil ? "Toi seul la vois." : "Toi seul la vois. Tu peux la remplacer\u{00A0}; la vider ne l’efface pas.", optional: true) {
            WordsField(label: "Ta note", prompt: "Ce que tu as bu, l’ambiance…", text: Binding(get: { d.note ?? f.note ?? "" }, set: { v in put { $0.note = v == f.note ? nil : v } }), max: VisitDraft.noteMax)
        }
        VStack(alignment: .leading, spacing: T.s2) {
            if f.photo != nil, d.photo == nil { Text("Une photo est déjà là. Une nouvelle la remplace.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            PhotoPart(title: "Ta photo", hint: "Toi seul la vois. Sa position et les réglages de l’appareil sont effacés avant l’envoi.", optional: true, pick: f.photo == nil ? "Ajouter une photo" : "Remplacer la photo",
                      photo: Binding(get: { d.photo }, set: { v in put { $0.photo = v } }), model: model)
        }
        Button { asking = true } label: { Label("Supprimer ce passage", kit: .trash) }.buttonStyle(DangerStyle()).disabled(model.busy).padding(.top, T.s3)
    }
}
