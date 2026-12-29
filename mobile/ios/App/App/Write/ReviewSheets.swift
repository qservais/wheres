import SwiftUI

/// Donner, changer ou supprimer son avis sur un café. Ce qui devient public est dit avant l'envoi.
struct ReviewSheet: View {
    let spot: Spot
    @ObservedObject var model: WriteModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var heard = Heard<ReviewPage>()
    @State private var asking = false

    var body: some View {
        let page = router.signedIn == false ? nil : heard.value
        WriteFrame(title: "Ton avis", detail: spot.name, pose: step == .failed ? nil : .review, step: step.rawValue, bare: scene) {
            if router.signedIn == false { guest.transition(.nextStep) } else {
                switch heard.shown {
                case .waiting: FormWaiting().transition(.nextStep)
                case .guest: guest.transition(.nextStep)
                case .failed: Unavailable(kept: "Rien n’est perdu.") { heard.retrying(); Task { await load() } }.padding(.horizontal, -T.s4).transition(.nextStep)
                case .ready(let page):
                    VStack(alignment: .leading, spacing: T.s5) {
                        if page.canWrite { form(page) } else { confirm }
                        if page.mine != nil { remove.padding(.horizontal, scene ? T.s4 : 0) }
                    }
                    .transition(.nextStep)
                }
            }
        } foot: {
            if let page, page.canWrite {
                SendButton(title: page.mine == nil ? "Publier mon avis" : "Mettre à jour", busy: model.busy) { publish(page) }
            }
        }
        .task { await load() }
        .alert("Supprimer ton avis\u{00A0}?", isPresented: $asking) {
            Button("Supprimer", role: .destructive) { if let id = page?.mine?.id { Task { if await model.erase(review: id, spot) { dismiss(); router.say("Avis supprimé.") } } } }
            Button("Garder", role: .cancel) {}
        } message: { Text("Il disparaît de la fiche, et les woffees qu’il t’a donnés aussi.") }
    }
    /// Ce que montre la feuille : quand il change, la suite se découvre.
    private enum Step: String { case scene, waiting, failed, form }
    private var step: Step {
        if scene { return .scene }
        switch heard.shown { case .waiting: return .waiting; case .failed: return .failed; default: return .form }
    }
    /// Rien à écrire ici : pas de compte, ou pas encore de visite confirmée. La feuille devient une scène.
    private var scene: Bool {
        if router.signedIn == false { return true }
        switch heard.shown { case .guest: return true; case .ready(let page): return !page.canWrite; default: return false }
    }
    private func load() async {
        let a = await model.reviews(spot.id)
        guard !Task.isCancelled else { return }
        if a?.status == 200, a?.body["signedIn"] as? Bool == false { // la session a expiré : le brouillon attend son membre
            guard router.signedIn == true else { return router.learned(signedIn: false) }
            router.signIn(toWrite: .review(spot)); return router.say("Ta session a expiré. Ce que tu as écrit t’attend.")
        }
        heard.hear(a, ReviewPage.init)
    }
    private func publish(_ page: ReviewPage) {
        let had = page.mine != nil
        if let p = draft.problem(page) { return model.warn(p) }
        Task {
            guard let won = await model.publish(spot, was: page.mine) else { return }
            dismiss()
            router.say(had ? "Avis mis à jour." : won > 0 ? "+\(won) woffees. Avis publié. Merci\u{00A0}!" : "Avis publié. Merci\u{00A0}!")
        }
    }
    private var draft: ReviewDraft { model.drafts.reviews[spot.id] ?? ReviewDraft() }
    private func put(_ change: (inout ReviewDraft) -> Void) { var d = draft; change(&d); model.drafts.reviews[spot.id] = d }

    private var guest: some View {
        SceneState(tone: .praline, title: "Un avis, un passage", text: "Connecte-toi pour donner ton avis. Seuls ceux qui ont confirmé leur visite sur place ont la parole.", pose: .review, top: 76) {
            Button("Me connecter") { router.signIn(toWrite: .review(spot)) }.buttonStyle(ActStyle(main: true))
        }
    }
    private var remove: some View { Button { asking = true } label: { Label("Supprimer mon avis", kit: .trash) }.buttonStyle(DangerStyle()).disabled(model.busy) }
    private var confirm: some View {
        SceneState(tone: .praline, title: "D’abord, un café", text: "Confirme une visite sur place pour donner ton avis.", pose: .coffeeBreak, top: 76) {
            if let cafe = router.store.cafes.first(where: { $0.id == spot.id }) { Button("Tamponner") { router.afterClose(own: true) { router.stamp(cafe) } }.buttonStyle(ActStyle(main: true)) }
        }
    }

    @ViewBuilder private func form(_ page: ReviewPage) -> some View {
        let left = draft.left(page)
        if page.mine?.hidden == true { Problem(text: "Ton avis est masqué le temps qu’on le relise.") }
        WritePart(title: "Un mot pour les suivants", hint: left >= 0 ? "\(plural(left, "caractère restant", "caractères restants")). Sans lien, e-mail ni numéro." : "\(plural(-left, "caractère", "caractères")) de trop.") {
            WordsField(label: "Ton avis", prompt: "Ce qui t’a plu, ce qu’il faut commander…", text: Binding(get: { draft.text(page.mine) }, set: { v in put { $0.body = v } }), max: 2000)
        }
        if !page.groups.isEmpty {
            WritePart(title: "Ce qui t’a plu", optional: true) {
                ForEach(page.groups, id: \.name) { g in
                    if !g.name.isEmpty { Text(g.name).font(.subheadline.bold()).foregroundStyle(T.muted).padding(.top, T.s1) }
                    Flow { ForEach(g.tags, id: \.tag) { t in FilterChip(label: t.label, on: draft.picked(page.mine).contains(t.tag)) { var on = draft.picked(page.mine); if on.remove(t.tag) == nil { on.insert(t.tag) }; put { $0.tags = on } } } }
                }
            }
        }
        VStack(alignment: .leading, spacing: T.s2) {
            Label { Text("Tout le monde verra ton avis, le mois de ta publication et «\u{00A0}Visite confirmée\u{00A0}». Ton pseudo aussi, si ton profil est public\u{00A0}; sinon, «\u{00A0}Membre\u{00A0}».") } icon: { KitIcon(.eye, size: 20) }
            Label { Text("Ta note et ta photo de passage restent pour toi.") } icon: { KitIcon(.lock, size: 20) }
        }
        .font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
    }
}

/// L'avis de quelqu'un d'autre : le signaler, bloquer son auteur, ou y répondre quand on gère le café.
struct AboutReviewSheet: View {
    let what: Writing, spot: Spot, review: String, author: String
    @ObservedObject var model: WriteModel
    @EnvironmentObject private var router: AppRouter
    @State private var reason = ""
    @State private var asking = false
    @State private var own = false
    @State private var manages = false
    @State private var done: (title: String, text: String)?

    var body: some View {
        WriteFrame(title: "Cet avis", detail: "\(author), \(spot.name)", pose: .message, step: done != nil ? "fait" : own ? "le mien" : "", bare: done != nil || own) {
            if let done { WriteDone(title: done.title, text: done.text).transition(.nextStep) } else if own {
                SceneState(tone: .praline, title: "C’est ton avis", text: "Tu peux le changer ou le supprimer.", pose: .review, top: 76) { Button("Modifier mon avis") { router.write(.review(spot)) }.buttonStyle(ActStyle(main: true)) }.transition(.nextStep)
            } else {
                if manages { answer }
                WritePart(title: "Signaler", hint: "Les signalements sont examinés sous 24 heures.") {
                    WordsField(label: "Pourquoi le signaler, facultatif", prompt: "Pourquoi\u{00A0}? (facultatif)", text: $reason, max: 500, lines: 2)
                    Button("Signaler cet avis") {
                        Task { if let hidden = await model.report(review, spot, reason: reason, what) { done = hidden ? ("Merci", "L’avis est masqué le temps d’être examiné.") : ("Merci, c’est transmis", "Les signalements sont examinés sous 24 heures.") } }
                    }
                    .buttonStyle(ActStyle()).disabled(model.busy)
                }
                WritePart(title: "Bloquer son auteur", hint: "Tu ne verras plus aucun avis de ce membre, et on examine celui-ci sous 24 heures.") {
                    if router.signedIn == true { Button("Bloquer ce membre") { asking = true }.buttonStyle(DangerStyle()).disabled(model.busy) }
                    else { Button("Me connecter pour bloquer") { router.signIn(toWrite: what) }.buttonStyle(ActStyle()) }
                }
            }
        } foot: { EmptyView() }
        .task {
            guard router.signedIn == true else { return }
            if let page = (await model.reviews(spot.id)).flatMap({ $0.status == 200 ? ReviewPage($0.body) : nil }), page.mine?.id == review { own = true; return }
            manages = await model.answerable(review, spot.id)
        }
        .alert("Bloquer ce membre\u{00A0}?", isPresented: $asking) {
            Button("Bloquer", role: .destructive) { Task { if await model.block(author: review, what) { done = ("Membre bloqué", "Tu ne verras plus ses avis. Pour le débloquer\u{00A0}: Réglages, Membres bloqués.") } } }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Tu ne verras plus aucun avis de ce membre. S’il était ton ami, il ne l’est plus.") }
    }

    private var answer: some View {
        let text = Binding(get: { model.drafts.replies[review] ?? "" }, set: { model.drafts.replies[review] = $0 })
        return WritePart(title: "Répondre au nom du café", hint: "Une seule réponse, publique. Elle ne se modifie plus ensuite.") {
            WordsField(label: "Ta réponse", prompt: "Ta réponse", text: text, max: 500, lines: 3)
            Button("Publier la réponse") { Task { if await model.reply(review, spot, what) { done = ("Réponse publiée", "Elle s’affiche sous l’avis, sur la fiche du café.") } } }
                .buttonStyle(ActStyle(main: true)).disabled(model.busy || text.wrappedValue.trimmed.isEmpty)
        }
    }
}
