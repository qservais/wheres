import SwiftUI

/// Proposer un café, une correction ou une photo : le sujet, les réponses, la relecture, puis l'envoi. Sans compte, tout se remplit ; il n'est demandé qu'à la fin.
struct ProposeSheet: View {
    let what: Writing, cafe: String?, kind: String?, day: Int?
    @ObservedObject var model: WriteModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var form: ProposalForm?
    @State private var failed = false
    @State private var sent = false
    @State private var alike: [Lookalike] = []
    @State private var fault: Fault?

    private var slot: String { cafe ?? "nouveau" }
    private var p: Proposal { model.drafts.proposals[slot] ?? Proposal(kind: cafe == nil ? "new_place" : nil) }
    private func put(_ change: (inout Proposal) -> Void) { var d = p; change(&d); model.drafts.proposals[slot] = d }
    private func value(_ name: String) -> Binding<String> { Binding(get: { p[name] }, set: { v in put { $0[name] = v } }) }
    private var today: String { Heure.key(Clock.now()) }

    var body: some View {
        WriteFrame(title: title, detail: form?.cafe.map { "\($0.name), \($0.address)" }, pose: failed ? nil : .review, fault: fault, step: step.rawValue, bare: sent) {
            if sent {
                SceneState(tone: .praline, title: "Bien reçu\u{00A0}!", text: "La rédaction va vérifier ta proposition.", pose: .approved, top: 76) {
                    Button("Mes contributions") { dismiss(); router.open(.contributions) }.buttonStyle(ActStyle(main: true))
                    Button("Terminé") { dismiss() }.buttonStyle(ActStyle())
                }
                .transition(.nextStep)
            } else if let form {
                switch step {
                case .alike: lookalikes(form).transition(.nextStep)
                case .subject: subjects(form).transition(.nextStep)
                case .recap: recap(form).transition(.nextStep)
                default: VStack(alignment: .leading, spacing: T.s5) { fields(form) }.transition(.nextStep)
                }
            } else if failed {
                Unavailable(kept: "Rien n’est perdu.") { Task { await load() } }.padding(.horizontal, -T.s4).transition(.nextStep) // l'état a déjà sa marge
            } else { FormWaiting().transition(.nextStep) }
        } foot: { if !sent, let form, p.kind != nil { foot(form) } }
        .task { await load() }
        .onChange(of: model.drafts.proposals[slot]?.written) { _ in fault = nil }
    }
    /// Où l'on en est : la page se rouvre en haut à chaque étape.
    private enum Step: String { case waiting, failed, subject, fields, recap, alike, sent }
    private var step: Step { sent ? .sent : form == nil ? (failed ? .failed : .waiting) : !alike.isEmpty ? .alike : p.kind == nil ? .subject : p.ready ? .recap : .fields }
    private var title: String {
        guard !sent else { return "Merci" }
        if let k = p.kind, k != "new_place" { return form?.kinds.first { $0.kind == k }?.label ?? "Signaler une modification" }
        return cafe == nil ? "Proposer un café" : "Que faut-il corriger\u{00A0}?"
    }
    private func load() async {
        failed = false
        let a = await router.relay("/api/contributions/form/" + (cafe.map { "?cafe=\($0)" } ?? ""), tries: 12)
        guard !Task.isCancelled else { return }
        form = a.flatMap { $0.status == 200 ? ProposalForm($0.body) : nil }
        failed = form == nil
        guard let form, model.takeFresh(what) || model.drafts.proposals[slot] == nil else { return }
        if let wanted = cafe == nil ? "new_place" : kind { put { $0.aim(wanted, day: day, form) } }
    }

    // MARK: Le bas de la feuille

    @ViewBuilder private func foot(_ form: ProposalForm) -> some View {
        if !alike.isEmpty {
            Button("Modifier") { alike = []; put { $0.ready = false } }.buttonStyle(ActStyle())
            SendButton(title: form["match.other"], busy: model.busy) { put { $0.distinct = true }; send() }
        } else if p.ready {
            if !p.unsure { Button("Modifier") { model.warn(nil); put { $0.ready = false } }.buttonStyle(ActStyle()) }
            if router.signedIn == false { SendButton(title: form["login"], busy: false) { router.signIn(toWrite: what) } }
            else { SendButton(title: p.unsure ? "Renvoyer" : "Envoyer", busy: model.busy) { send() } }
        } else {
            SendButton(title: "Vérifier", busy: false) { if let e = p.problem(today: today) { fault = Fault(form[e], at: place(of: e, form)) } else { model.warn(nil); put { $0.ready = true } } }
        }
    }
    /// Le champ dont parle un refus, par son intitulé.
    private func place(of e: String, _ f: ProposalForm) -> String? {
        switch (e, p.kind) {
        case ("err.day", _): f["days"]
        case ("err.hours", "hours"): p.badDay.map { "j\($0)" }
        case ("err.hours", _), ("err.choice", "exception"): f["kind.hours"]
        case ("err.date", "closure"): f["closure.until"]
        case ("err.date", _): f["date"]
        case ("err.choice", "closure"): Self.event
        case ("err.choice", "address"): f["address.moved"]
        case ("err.choice", "attribute"): f[p["attribut"].isEmpty ? "attribute.which" : "attribute.has"]
        case ("err.choice", "photo"): f["photo.use"]
        case ("err.address", _): f["address.new"]
        case ("err.photo_missing", _): f["photo.file"]
        case ("err.rights", _): "droits"
        case ("err.credit", _): f["photo.credit"]
        case ("err.place", _): f[p["nom"].tidy.utf16.count < 2 ? "place.name" : "place.city"]
        case ("err.where", _): f["place.where"]
        case ("err.link", _): f["place.link"]
        case ("err.reason", _), ("err.text", _): f[p.wordsLabel]
        default: nil
        }
    }
    private static let event = "Que se passe-t-il\u{00A0}?"
    private func send() {
        Task {
            switch await model.propose(slot, cafe: cafe, what) {
            case .yes: alike = []; sent = true; UIAccessibility.post(notification: .screenChanged, argument: nil)
            case .no: break
            case .lookalikes(let found): alike = found; UIAccessibility.post(notification: .screenChanged, argument: nil)
            }
        }
    }

    // MARK: Les étapes

    private static let icons = ["hours": KitIcon.Name.clock, "exception": .calendar, "closure": .door, "address": .pin, "attribute": .coffee, "photo": .camera, "other": .edit]
    /// Les sujets, au menu : une seule feuille, un nom en grand par ligne, et on en touche un.
    private func subjects(_ form: ProposalForm) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(form.kinds) { k in
                Button { Haptic.choice(); model.warn(nil); put { $0.kind = k.kind } } label: { SubjectLine(title: k.label, detail: k.detail, icon: Self.icons[k.kind] ?? .edit, last: k.id == form.kinds.last?.id) }
                    .buttonStyle(PressStyle()).accessibilityLabel([k.label, k.detail].compactMap { $0 }.joined(separator: ", "))
            }
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s4)
        .background(T.paperHi).torn(.bottom, depth: 8, seed: TornEdge.seed("sujets"), fibre: nil)
    }
    /// Ce qui va partir, sur un seul papier, à relire.
    private func recap(_ form: ProposalForm) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            TapedTitle(form["recap"], size: .points(26)).padding(.bottom, -T.s5).zIndex(1)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(p.recap(form).enumerated()), id: \.offset) { n, line in
                    VStack(alignment: .leading, spacing: 2) { Text(line.label).font(.subheadline).foregroundStyle(T.muted); Text(line.value).font(.body.bold()).foregroundStyle(T.cobalt) }
                        .fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .top) { if n > 0 { Hairline() } }.accessibilityElement(children: .combine)
                }
                if let photo = p.photo { Thumb(data: photo, whole: 160).padding(.vertical, T.s3) }
            }
            .padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s4)
            .background(T.paperHi).torn(.bottom, depth: 8, seed: TornEdge.seed("relecture"), fibre: nil)
            if p.photo != nil { FineText(text: p["usage"] == "gallery" ? "Avec ta photo, proposée pour la galerie." : "Avec ta photo\u{00A0}: elle sert à vérifier et reste privée.") }
            if p.unsure { FineText(text: "Le service n’a pas répondu. Tu peux renvoyer cette proposition telle quelle\u{00A0}: elle ne sera jamais enregistrée deux fois.") }
            else if router.signedIn == false { FineText(text: "Un compte sert à te répondre et à compter tes contributions. Ta proposition t’attend, photo comprise.") }
        }
    }
    private func lookalikes(_ form: ProposalForm) -> some View {
        VStack(alignment: .leading, spacing: T.s4) {
            TapedTitle(form["match.title"], size: .points(26))
            Text(form["match.body"]).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) { ForEach(alike) { m in Button { dismiss(); router.go(m.href) } label: { NavRow(title: m.name, kit: .pin, detail: m.address) }.buttonStyle(PressStyle()) } }
        }
    }

    @ViewBuilder private func fields(_ f: ProposalForm) -> some View {
        if cafe != nil { Button { model.warn(nil); put { $0.kind = nil } } label: { Label("Changer de sujet", kit: .chevronLeft) }.buttonStyle(SmallAct()) }
        switch p.kind {
        case "hours":
            WritePart(title: f["days"], hint: f["days.hint"]) { ForEach(0..<7, id: \.self) { d in dayRow(d, f) } }
        case "exception":
            DayPick(label: f["date"], day: value("date"), from: today, to: Proposal.lastDay(today), clears: false)
            WritePart(title: f["kind.hours"]) {
                Pills(items: [("closed", f["day.closed"]), ("open", f["day.open"])], on: value("etat"))
                if p["etat"] == "open" { TimePick(label: f["from"], time: value("ex-o1")); TimePick(label: f["to"], time: value("ex-c1")) }
            }
        case "closure":
            WritePart(title: Self.event) {
                Pills(items: (["temporary", "permanent"] + (f.cafe?.published == false ? ["reopened"] : [])).map { ($0, f["closure.\($0)"]) }, on: value("etat"))
                if p["etat"] == "temporary" {
                    let year = Int(today.prefix(4)) ?? 2026
                    DayPick(label: f["closure.since"], day: value("du"), from: "\(year - 1)-01-01", to: "\(year + 1)-12-31")
                    DayPick(label: f["closure.until"], day: value("au"), from: "\(year)-01-01", to: "\(year + 2)-12-31")
                }
            }
        case "address":
            WritePart(title: f["now"]) { Text([f.cafe?.address, f.cafe?.postalCode].compactMap { $0 }.joined(separator: ", ")).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            LineField(label: f["address.new"], text: value("adresse"), max: 200)
            LineField(label: "\(f["address.cp"]) (facultatif)", text: value("cp"), max: 12)
            WritePart(title: f["address.moved"]) { Pills(items: [("oui", f["yes"]), ("non", f["no"])], on: value("demenage")) }
        case "attribute":
            WritePart(title: f["attribute.which"]) { Pills(items: f.attributes.map { ($0.id, $0.label) }, on: value("attribut")) }
            if let a = f.attributes.first(where: { $0.id == p["attribut"] }) { FineText(text: a.present ? "Aujourd’hui, la fiche dit que oui." : "Aujourd’hui, la fiche n’en parle pas.") }
            WritePart(title: f["attribute.has"]) { Pills(items: [("yes", f["yes"]), ("no", f["no"]), ("unknown", f["unknown"])], on: value("valeur")) }
        case "photo":
            photo(f, title: f["photo.file"], hint: "La position et les réglages de l’appareil sont effacés avant l’envoi.")
            WritePart(title: f["photo.use"]) { Pills(items: [("proof", f["photo.proof"]), ("gallery", f["photo.gallery"])], on: value("usage")) }
            if p["usage"] == "gallery" {
                VStack(spacing: 0) { ForEach([("droits", "photo.rights"), ("publication", "photo.publish"), ("personnes", "photo.people")], id: \.0) { name, text in agree(name, f[text]) } }.modifier(FaultMark(label: "droits"))
                LineField(label: f["photo.credit"], text: value("credit"), max: 60)
            }
        case "new_place":
            LineField(label: f["place.name"], text: value("nom"), max: 120)
            LineField(label: f["place.city"], text: value("ville"), max: 80)
            VStack(alignment: .leading, spacing: T.s4) { // l'un ou l'autre : la consigne reste en retrait, les deux champs portent leur nom
                VStack(alignment: .leading, spacing: T.s2) {
                    FineText(text: f["place.where"])
                    LineField(label: f["place.address"], text: value("adresse"), max: 200)
                }
                LineField(label: f["place.link"], prompt: "https://", text: value("lien"), max: 500, web: true)
            }
            .modifier(FaultMark(label: f["place.where"]))
        default: EmptyView()
        }
        WritePart(title: f[p.wordsLabel], hint: p.kind == "closure" ? f["closure.why.hint"] : nil, optional: p.kind != "other" && !(p.kind == "closure" && p["etat"] == "permanent")) {
            WordsField(label: f[p.wordsLabel], prompt: "", text: value("texte"), max: 500, lines: 3)
        }
        if p.kind != "photo" { photo(f, title: f[p.photoLabel], hint: f["private"], optional: true) }
    }
    private func photo(_ f: ProposalForm, title: String, hint: String, optional: Bool = false) -> some View {
        PhotoPart(title: title, hint: hint, optional: optional, pick: f["photo.pick"], photo: Binding(get: { p.photo }, set: { v in put { $0.photo = v } }), model: model)
    }

    /// Un accord se donne, il n'est jamais coché d'avance.
    private func agree(_ name: String, _ text: String) -> some View {
        Toggle(isOn: Binding(get: { p[name] == "oui" }, set: { on in put { $0[name] = on ? "oui" : "" } })) { Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
            .tint(T.cobalt).padding(.vertical, T.s3).frame(minHeight: T.rowH).overlay(alignment: .bottom) { Hairline() }
    }

    private func dayRow(_ d: Int, _ f: ProposalForm) -> some View {
        let on = p.days.contains(d), name = Heure.jours[d].prefix(1).uppercased() + Heure.jours[d].dropFirst(), j = "j\(d)"
        return VStack(alignment: .leading, spacing: T.s2) {
            Button { Haptic.choice(); put { $0.toggle(d, f) } } label: {
                HStack(spacing: T.s3) {
                    KitTick(on: on)
                    VStack(alignment: .leading, spacing: 2) { Text(name).font(.body.bold()); Text(f.current(d)).font(.subheadline).foregroundStyle(T.muted) }.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(T.cobalt).frame(minHeight: T.rowH).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            if on {
                Pills(items: [("open", f["day.open"]), ("closed", f["day.closed"]), ("unknown", f["day.unknown"])], on: value(j))
                if p[j] == "open" {
                    TimePick(label: f["from"], time: value("\(j)-o1")); TimePick(label: f["to"], time: value("\(j)-c1"))
                    if p["\(j)-deux"] == "oui" {
                        Text(f["slot.2"]).font(.subheadline.bold()).foregroundStyle(T.cobalt).padding(.top, T.s1)
                        TimePick(label: f["from"], time: value("\(j)-o2")); TimePick(label: f["to"], time: value("\(j)-c2"))
                    }
                    Button(f[p["\(j)-deux"] == "oui" ? "slot.remove" : "slot.add"]) { put { $0["\(j)-deux"] = $0["\(j)-deux"] == "oui" ? "" : "oui" } }.buttonStyle(SmallAct())
                }
            }
        }
        .modifier(FaultMark(label: j)).padding(.bottom, on ? T.s3 : 0).overlay(alignment: .bottom) { Hairline() }
    }
}

/// Un sujet du menu : son nom comme un plat, ce qu'il couvre dessous, son dessin au bout. En très grand texte, la place va aux mots.
private struct SubjectLine: View {
    let title: String, detail: String?, icon: KitIcon.Name, last: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        HStack(spacing: T.s3) {
            VStack(alignment: .leading, spacing: 2) {
                PosterText(text: title, font: .section).foregroundStyle(T.cobalt)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(T.muted) }
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if !size.isAccessibilitySize { KitIcon(icon, size: 30).foregroundStyle(T.cobalt) }
        }
        .padding(.vertical, T.s3).frame(minHeight: T.rowH).contentShape(Rectangle())
        .overlay(alignment: .bottom) { if !last { T.cobalt.frame(height: 2) } }
    }
}
