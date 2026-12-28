import SwiftUI

/// Une proposition : ce qu'elle change, ce qu'on en sait, et la décision. Chaque décision passe par une feuille ou une question : jamais un seul toucher.
struct ProposalView: View {
    let id: String
    let active: Bool
    @StateObject private var desk = Desk<GestionCase>()
    @EnvironmentObject private var router: AppRouter
    @State private var deciding: Deciding?
    /// Ce qui était écrit quand le site a demandé de se reconnecter : en mémoire, le temps de l'écran et du membre.
    @State private var draft: GestionVerdict?
    @State private var asking: GestionCase.Act?

    var body: some View {
        PageFrame(title: "Proposition", active: active, read: { await desk.follow("/api/gestion/contributions/\(id)/") }, titled: false) {
            DeskGate(desk: desk, absent: ("Page introuvable", "Elle n’existe pas, ou ce compte n’y a pas accès.")) { c in
                CaseHead(c: c)
                if c.stale { Problem(text: "La fiche a changé depuis l’envoi.") }
                CaseChange(c: c)
                if let photo = c.photo { ProofPhoto(path: photo, label: "Photo jointe à la proposition") }
                CaseAround(c: c)
                CaseDecision(c: c, busy: desk.sending, confirm: { confirmLogin() }) { act in if act == .review || act == .reopen { asking = act } else { deciding = Deciding(verdict: draft?.act == act ? draft!.again(c) : GestionVerdict(act, c)); draft = nil } }
                    .sheet(item: $deciding) { VerdictForm(desk: desk, verdict: $0.verdict, confirm: confirmLogin).environmentObject(router) }
                    .confirmationDialog(asking?.title ?? "", isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } }, titleVisibility: .visible, presenting: asking) { act in
                        Button(act.title) { send(act, c.id) }
                    }
                CaseHistory(c: c)
            }
        }
        .onChange(of: desk.heard.value == nil) { if $0 { draft = nil } }
    }
    private func send(_ act: GestionCase.Act, _ id: String) {
        Task {
            guard let (sent, body) = await desk.send("/api/gestion/contributions/", [("id", id), ("action", act.rawValue)]) else { return }
            switch sent {
            case .done: router.say(body["message"] as? String ?? "C’est fait.")
            case .confirm: confirmLogin()
            case .refused(let text): router.say(text)
            case .unknown: router.say(Sent.lost)
            case .signIn: break
            }
        }
    }
    /// Une connexion de plus d'un jour ne décide pas : on se reconnecte au même compte, sans quitter l'écran.
    private func confirmLogin(keeping verdict: GestionVerdict? = nil) {
        draft = verdict; deciding = nil
        Task { if let id = await router.whoIs(tries: 3).id { router.confirmLogin(of: id, to: .decide) } else { router.say("Pas de réponse du site. Réessaie.") } }
    }
}

private struct Deciding: Identifiable { let verdict: GestionVerdict; var id: String { verdict.act.rawValue } }

extension GestionCase.Act {
    var title: String {
        switch self {
        case .review: "Repartir de la fiche actuelle"; case .accept: "Valider"; case .correct: "Corriger et valider"; case .refuse: "Refuser"
        case .duplicate: "C’est un doublon"; case .undo: "Annuler la validation"; case .reopen: "Remettre dans la file"
        }
    }
}

private struct CaseHead: View {
    let c: GestionCase
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PageTitle(text: c.name)
            Text("\(c.kindLabel) · \(c.statusLabel)").font(.body.bold())
            Text("Reçue le \(Moment.said(c.receivedAt, now: Date())) · \(c.author.map { "Éclaireur, \(plural($0.accepted, "validée", "validées"))" } ?? "compte supprimé")").font(.footnote).foregroundStyle(T.muted)
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        if let cafe = c.cafe { SiteRow(title: "Voir la fiche", icon: "eye", detail: [cafe.address, cafe.city].joined(separator: ", "), path: cafe.url) }
    }
}

/// Avant, après. Sur un téléphone, l'un sous l'autre.
private struct CaseChange: View {
    let c: GestionCase
    var body: some View {
        MeGroup(title: "Ce qui est proposé") {
            if let says = c.says { Text(says).font(.body.bold()).padding(.vertical, T.s2) }
            ForEach(c.rows, id: \.label) { r in
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.label).font(.footnote).foregroundStyle(T.muted)
                    if r.changed, !r.before.isEmpty { Text("Avant : \(r.before)").font(.subheadline).foregroundStyle(T.muted) }
                    Text(r.after).font(r.changed ? .body.bold() : .body)
                    if !r.changed { Text("Identique à la fiche").font(.footnote).foregroundStyle(T.muted) }
                }
                .padding(.vertical, T.s2).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }.accessibilityElement(children: .combine)
            }
            if let text = c.text { Text("« \(text) »").font(.body).padding(.vertical, T.s2).textSelection(.enabled) }
            if let link = OutRow.web(c.value.link) { Link(destination: link) { NavRow(title: "Ouvrir son lien", icon: "arrow.up.right", detail: link.host) }.accessibilityHint("S’ouvre dans Safari") }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
    }
}

/// Une photo de la rédaction : elle demande la session, et ne reste qu'en mémoire.
private struct ProofPhoto: View {
    let path: String, label: String
    @EnvironmentObject private var router: AppRouter
    @State private var image: UIImage?
    @State private var failed = false
    var body: some View { PassageShot(image: image, failed: failed, label: label) { failed = false; Task { await load() } }.task(id: path) { await load() } }
    private func load() async {
        let got = await router.readPhoto(path)
        guard !Task.isCancelled else { return }
        image = got; failed = got == nil
    }
}

private struct CaseAround: View {
    let c: GestionCase
    var body: some View {
        if !c.near.isEmpty { MeGroup(title: "Cafés proches", note: "Vérifie qu’il n’est pas déjà dans le guide.") { ForEach(c.near, id: \.url) { SiteRow(title: $0.name, detail: $0.address, path: $0.url) } } }
        if !c.twins.isEmpty {
            MeGroup(title: "Autres signalements") {
                ForEach(c.twins) { t in
                    SiteRow(title: t.same ? "Dit la même chose" : t.says, detail: "\(Moment.said(t.at, now: Date())) · \(t.open ? "en attente" : "déjà réglé")", path: "/fr/profil/gestion/contributions/\(t.id)/")
                    if let photo = t.photo { ProofPhoto(path: photo, label: "Photo de ce signalement").padding(.vertical, T.s2) }
                }
            }
        }
    }
}

private struct CaseDecision: View {
    let c: GestionCase
    let busy: Bool
    let confirm: () -> Void
    let decide: (GestionCase.Act) -> Void
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if let blocked = c.decision.blocked { Problem(text: blocked) }
            if let warning = c.decision.warning { Text(warning).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            if !c.isOpen { Button(c.next == nil ? "Retour à la file" : "Proposition suivante") { router.go("/fr/profil/gestion/contributions/" + (c.next.map { "\($0)/" } ?? "")) }.buttonStyle(ActStyle(main: true)) }
            if c.decision.confirm, !c.decision.actions.isEmpty {
                Text("Ta connexion date de plus de 24 h. Confirme que c’est toi avant de décider.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                Button("Confirmer que c’est moi", action: confirm).buttonStyle(ActStyle(main: true))
            } else {
                ForEach(c.decision.actions, id: \.self) { act in
                    if act == .refuse || act == .undo { Button(act.title) { decide(act) }.buttonStyle(DangerStyle()) } else { Button(act.title) { decide(act) }.buttonStyle(ActStyle(main: act == .accept)) }
                }
                .disabled(busy)
            }
        }
    }
}

private struct CaseHistory: View {
    let c: GestionCase
    var body: some View {
        if !c.history.isEmpty || c.source != nil || c.memberReason != nil {
            MeGroup(title: "Historique") {
                if let source = c.source { Text("Vérifié par : \(source)").padding(.vertical, T.s1) }
                if let reason = c.memberReason { Text("Dit au membre : \(reason)").padding(.vertical, T.s1) }
                ForEach(Array(c.history.enumerated()), id: \.offset) { _, h in Text("\(h.action), \(h.by), \(Moment.said(h.at, now: Date()))").foregroundStyle(T.muted).padding(.vertical, T.s1) }
            }
            .font(.subheadline).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Décider

private struct VerdictForm: View {
    @ObservedObject var desk: Desk<GestionCase>
    let confirm: (GestionVerdict) -> Void
    @State private var verdict: GestionVerdict
    @State private var problem: String?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    init(desk: Desk<GestionCase>, verdict: GestionVerdict, confirm: @escaping (GestionVerdict) -> Void) { self.desk = desk; self.confirm = confirm; _verdict = State(initialValue: verdict) }

    var body: some View {
        FormSheet(title: verdict.act.title, button: verdict.act.title, danger: verdict.act == .refuse || verdict.act == .undo, busy: desk.sending, problem: problem, send: send) {
            VStack(alignment: .leading, spacing: 2) { Text(verdict.about.name).font(.body.bold()); if let says = verdict.about.says { Text(says).font(.body) } }.foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            if verdict.act == .correct { CorrectionFields(fix: $verdict.fix) }
            if verdict.needsSource { TextArea(label: "Comment as-tu vérifié\u{00A0}?", hint: "Adresse web, ou « appelé ce matin »", text: $verdict.source, limit: 500) }
            if verdict.act == .refuse { TextArea(label: "Pourquoi\u{00A0}? Le membre le lira.", text: $verdict.reason, limit: 500) }
            if verdict.act == .undo {
                if let note = verdict.about.decision.undoNote { Text(note).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                TextArea(label: "Un mot pour le membre, facultatif", text: $verdict.reason, limit: 500)
            }
            if verdict.act == .duplicate { VStack(alignment: .leading, spacing: T.s2) { title("Garder plutôt"); ForEach(verdict.about.twins) { keep($0) } } }
            if !verdict.openTwins.isEmpty {
                VStack(alignment: .leading, spacing: T.s2) {
                    title(verdict.act == .refuse ? "Refuser aussi, avec la même raison" : "Régler aussi")
                    ForEach(verdict.openTwins) { t in Pledge(text: line(t), on: Binding { verdict.twins.contains(t.id) } set: { if $0 { verdict.twins.insert(t.id) } else { verdict.twins.remove(t.id) } }) }
                }
            }
            if verdict.needsManager { Pledge(text: "Le gérant de cette fiche est prévenu.", on: $verdict.managerKnows) }
        }
        .onChange(of: verdict) { _ in problem = nil }
        .covering(keeps: verdict.act == .correct || !verdict.source.isEmpty || !verdict.reason.isEmpty)
    }
    private func title(_ text: String) -> some View { Text(text).font(.body.bold()).foregroundStyle(T.cobalt).accessibilityAddTraits(.isHeader) }
    private func line(_ t: GestionCase.Twin) -> String { "\(t.same ? "Dit la même chose" : t.says), \(Moment.said(t.at, now: Date()))" }
    private func keep(_ t: GestionCase.Twin) -> some View {
        let on = verdict.keep == t.id
        return Button { Haptic.choice(); verdict.keep = t.id } label: {
            HStack(spacing: T.s3) { Image(systemName: on ? "checkmark.circle.fill" : "circle").accessibilityHidden(true); Text(line(t)).multilineTextAlignment(.leading) }
                .font(.body).foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func send() {
        problem = verdict.problem
        if let problem { return announce(problem) }
        Task {
            guard let (sent, body) = await desk.send("/api/gestion/contributions/", verdict.fields) else { return }
            switch sent {
            case .done: Haptic.success(); dismiss(); router.say(body["message"] as? String ?? "C’est fait.")
            case .confirm: confirm(verdict)
            case .refused(let text): problem = text; announce(text)
            case .unknown:
                if let now = desk.heard.value, now.status != verdict.about.status { dismiss(); return router.say("Le statut a changé. Relis la décision avant de continuer.") }
                problem = Sent.lost; announce(Sent.lost)
            case .signIn: break
            }
        }
    }
}

/// Les champs du sujet, remplis avec ce que le membre a proposé.
private struct CorrectionFields: View {
    @Binding var fix: Correction
    var body: some View {
        switch fix.kind {
        case "hours":
            VStack(alignment: .leading, spacing: 0) {
                ForEach(fix.days.keys.sorted(), id: \.self) { d in DayEditor(day: d, slots: Binding { fix.unknown.contains(d) ? nil : fix.days[d] } set: { fix.set(d, $0 ?? []) }) }
                Menu("Ajouter un jour") { ForEach((0..<7).filter { fix.days[$0] == nil }, id: \.self) { d in Button(Heure.jours[d].capitalized) { fix.set(d, fix.known[d] ?? []) } } }
                    .font(.body.bold()).foregroundStyle(T.cobalt).frame(minHeight: T.actionH).disabled(fix.days.count == 7)
            }
        case "exception":
            DayPicker(label: "Date", key: $fix.date)
            Choices(label: "Ce jour-là", items: [(true, "Fermé"), (false, "Ouvert")], on: $fix.closed)
            if fix.closed == false { VStack(alignment: .leading, spacing: 0) { SlotEditor(slot: $fix.slot) } }
        case "closure":
            Choices(label: "Ce qui se passe", items: [("temporary", "Fermé un moment"), ("permanent", "Fermé pour de bon"), ("reopened", "Rouvert")], on: Binding { fix.state.isEmpty ? nil : fix.state } set: { fix.state = $0 ?? "" })
            if fix.state == "temporary" { OptionalDay(label: "Depuis le", key: $fix.from); OptionalDay(label: "Jusqu’au", key: $fix.to) }
            TextArea(label: fix.state == "permanent" ? "Comment le sais-tu\u{00A0}?" : "Précision, facultative", text: $fix.text, limit: 500)
        case "address":
            DeskField(label: "Adresse", text: $fix.address)
            DeskField(label: "Code postal, facultatif", text: $fix.postalCode, limit: 10, keyboard: .numbersAndPunctuation)
            Choices(label: "Le café a-t-il déménagé\u{00A0}?", items: [(true, "Oui"), (false, "Non")], on: $fix.moved)
        case "attribute":
            Choices(label: "La bonne réponse", items: [("yes", "Oui"), ("no", "Non"), ("unknown", "Impossible à dire")], on: Binding { fix.value.isEmpty ? nil : fix.value } set: { fix.value = $0 ?? "" })
        case "photo": DeskField(label: "Crédit", text: $fix.credit, limit: 60)
        default: EmptyView()
        }
    }
}
private struct OptionalDay: View {
    let label: String
    @Binding var key: String?
    var body: some View {
        if key == nil { Button("\(label)\u{00A0}: choisir une date") { key = Heure.key(Date()) }.buttonStyle(SmallAct()) }
        else {
            DayPicker(label: label, key: Binding { key ?? "" } set: { key = $0 })
            Button("Enlever cette date") { key = nil }.buttonStyle(SmallAct()).accessibilityLabel("Enlever la date : \(label)")
        }
    }
}
