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
    /// Une autre décision que celle du brouillon, à confirmer.
    @State private var instead: GestionCase.Act?

    var body: some View {
        PageFrame(title: desk.heard.value?.name ?? "Proposition", active: active, read: { await desk.follow("/api/gestion/contributions/\(id)/") }, compact: true) {
            DeskGate(desk: desk, absent: ("Page introuvable", "Elle n’existe pas, ou ce compte n’y a pas accès.")) { c in
                CaseHead(c: c)
                if c.stale { Problem(text: "La fiche a changé depuis l’envoi.") }
                if let blocked = c.decision.blocked { Problem(text: blocked) }
                if let warning = c.decision.warning { Text(warning).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                CaseChange(c: c)
                if let photo = c.photo { ProofPhoto(path: photo, label: "Photo jointe à la proposition") }
                CaseAround(c: c)
                CaseHistory(c: c)
                if c.decision.confirm, !c.decision.actions.isEmpty { Text("Ta connexion date de plus de 24 h. Confirme que c’est toi avant de décider.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .actionFooter {
            if !desk.absent, let c = desk.heard.value {
                CaseDecision(c: c, confirm: { confirmLogin() }) { act in if draft?.lost(to: act) == true { instead = act } else { decide(act, c) } }.disabled(desk.sending)
            }
        }
        .sheet(item: $deciding) { VerdictForm(desk: desk, verdict: $0.verdict, confirm: confirmLogin).environmentObject(router) }
        .confirmationDialog(asking?.title ?? "", isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } }, titleVisibility: .visible, presenting: asking) { act in
            Button(act.title) { send(act, id) }
        }
        .alert("Abandonner ce que tu as écrit\u{00A0}?", isPresented: Binding { instead != nil } set: { if !$0 { instead = nil } }, presenting: instead) { act in
            Button(act.asks ? act.title : "Abandonner", role: .destructive) { // le bouton nomme ce qui part au site
                draft = nil
                if act.asks { send(act, id) } else if let c = desk.heard.value { decide(act, c) } // une seule question : la suivante, iOS l'oublie pendant que l'alerte part, et le bouton ne répondait plus
            }
            Button("Garder", role: .cancel) {}
        } message: { _ in Text("Ta décision « \(draft?.act.title ?? "") » n’est pas envoyée.") }
        .onChange(of: desk.heard.value == nil) { if $0 { deciding = nil; asking = nil; instead = nil } } // le droit est parti : la feuille aussi
        .onChange(of: desk.heard.value == nil) { if $0 { draft = nil } }
    }
    private func decide(_ act: GestionCase.Act, _ c: GestionCase) {
        if act.asks { asking = act; return }
        deciding = Deciding(verdict: draft?.act == act ? draft!.again(c) : GestionVerdict(act, c)); draft = nil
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
        draft = verdict ?? draft; deciding = nil // une connexion abandonnée puis reprise garde encore le brouillon
        Task { if let id = await router.whoIs(tries: 3).id { router.confirmLogin(of: id, to: .decide) } else { router.say("Le service ne répond pas. Réessaie.") } }
    }
}

private struct Deciding: Identifiable { let verdict: GestionVerdict; var id: String { verdict.act.rawValue } }

extension GestionCase.Act {
    var hard: Bool { self == .refuse || self == .undo }
    /// Une simple question, sans formulaire.
    var asks: Bool { self == .review || self == .reopen }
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
            SectionTitle(text: c.kindLabel)
            Text(c.statusLabel).font(.body.bold())
            Text("Reçue le \(Moment.said(c.receivedAt, now: Date())) · \(c.author.map { "Éclaireur, \(plural($0.accepted, "validée", "validées"))" } ?? "compte supprimé")").font(.footnote).foregroundStyle(T.muted)
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        if let cafe = c.cafe { SiteRow(title: "Voir la fiche", icon: "eye", detail: [cafe.address, cafe.city].joined(separator: ", "), path: cafe.url) }
    }
}

/// Avant et Proposé, face à face ; ce qui ne change pas vient ensuite, en retrait.
private struct CaseChange: View {
    let c: GestionCase
    var body: some View {
        let changed = c.rows.filter(\.changed), same = c.rows.filter { !$0.changed }
        MeGroup(title: "Ce qui est proposé") {
            if let says = c.says { Text(says).font(.body.bold()).padding(.vertical, T.s2) }
            ForEach(changed, id: \.label) { r in
                VStack(alignment: .leading, spacing: T.s2) {
                    Text(r.label).font(.subheadline.bold())
                    SideBySide {
                        if !r.before.isEmpty { side("Avant", r.before, new: false) }
                        side("Proposé", r.after, new: true)
                    }
                }
                .padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }.accessibilityElement(children: .combine)
            }
            if !same.isEmpty {
                VStack(alignment: .leading, spacing: T.s1) {
                    Text("Inchangé").font(.subheadline.bold())
                    ForEach(same, id: \.label) { Text("\($0.label) : \($0.after)").font(.subheadline) }
                }
                .foregroundStyle(T.muted).padding(.vertical, T.s3).accessibilityElement(children: .combine)
            }
            if let text = c.text { Text("« \(text) »").font(.body).padding(.vertical, T.s2).textSelection(.enabled) }
            if let link = OutRow.web(c.value.link) { Link(destination: link) { NavRow(title: "Ouvrir son lien", icon: "arrow.up.right", detail: link.host) }.accessibilityHint("S’ouvre dans Safari") }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
    }
    private func side(_ name: String, _ text: String, new: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.footnote).foregroundStyle(T.muted)
            Text(text).font(new ? .body.bold() : .body).foregroundStyle(new ? T.cobalt : T.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// La décision, toujours en bas : la principale, et le reste dans un menu dès qu'il y en a plus d'une autre.
private struct CaseDecision: View {
    let c: GestionCase
    let confirm: () -> Void
    let decide: (GestionCase.Act) -> Void
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        if c.decision.confirm, !c.decision.actions.isEmpty { Button("Confirmer que c’est moi", action: confirm).buttonStyle(ActStyle(main: true)) } else {
            let first = c.isOpen ? c.decision.actions.first { $0 == .accept } ?? c.decision.actions.first { !$0.hard } : nil
            let rest = c.decision.actions.filter { $0 != first }
            if rest.count == 1 { button(rest[0]) } else if rest.count > 1 {
                Menu { ForEach(rest, id: \.self) { act in Button(act.title, role: act.hard ? .destructive : nil) { decide(act) } } } label: { Text(first == nil && c.isOpen ? "Décider" : "Autre décision") }
                    .menuStyle(.button).buttonStyle(ActStyle())
            }
            if let first { button(first) } else if !c.isOpen {
                Button(c.next == nil ? "Retour à la file" : "Suivante") { router.go("/fr/profil/gestion/contributions/" + (c.next.map { "\($0)/" } ?? "")) }.buttonStyle(ActStyle(main: true)).accessibilityLabel(c.next == nil ? "Retour à la file" : "Proposition suivante")
            }
        }
    }
    @ViewBuilder private func button(_ act: GestionCase.Act) -> some View {
        if act.hard { Button(act.title) { decide(act) }.buttonStyle(DangerStyle()) } else { Button(act.title) { decide(act) }.buttonStyle(ActStyle(main: act == .accept)) }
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
    @State private var fault: Fault?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    init(desk: Desk<GestionCase>, verdict: GestionVerdict, confirm: @escaping (GestionVerdict) -> Void) { self.desk = desk; self.confirm = confirm; _verdict = State(initialValue: verdict) }

    var body: some View {
        FormSheet(title: verdict.act.title, button: verdict.act.title, danger: verdict.act == .refuse || verdict.act == .undo, busy: desk.sending, dirty: verdict.touched, fault: $fault, filled: verdict, send: send) {
            VStack(alignment: .leading, spacing: 2) { Text(verdict.about.name).font(.body.bold()); if let says = verdict.about.says { Text(says).font(.body) } }.foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            if verdict.act == .correct { CorrectionFields(fix: $verdict.fix) }
            if verdict.needsSource { TextArea(label: GestionVerdict.askSource, hint: "Adresse web, ou «\u{00A0}appelé ce matin\u{00A0}»", text: $verdict.source, limit: 500) }
            if verdict.act == .refuse { TextArea(label: GestionVerdict.askReason, text: $verdict.reason, limit: 500) }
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
            if verdict.needsManager { Pledge(text: GestionVerdict.askManager, on: $verdict.managerKnows) }
        }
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
        fault = verdict.faulty.map { Fault($0.why, at: $0.at) }
        guard fault == nil else { return }
        Task {
            guard let (sent, body) = await desk.send("/api/gestion/contributions/", verdict.fields) else { return }
            switch sent {
            case .done: Haptic.success(); dismiss(); router.say(body["message"] as? String ?? "C’est fait.")
            case .confirm: confirm(verdict)
            case .refused(let text): fault = Fault(text)
            case .unknown:
                if let now = desk.heard.value, now.status != verdict.about.status { dismiss(); return router.say("Le statut a changé. Relis la décision avant de continuer.") }
                fault = Fault(Sent.lost)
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
