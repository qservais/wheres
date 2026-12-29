import PhotosUI
import SwiftUI

/// Une fiche que je gère : ce qui est en ligne, et une feuille par chose à changer.
struct OwnerCafeView: View {
    let id: String
    let active: Bool
    @StateObject private var desk = Desk<OwnerCafe>()
    @EnvironmentObject private var router: AppRouter
    @State private var form: OwnerForm?

    private var api: String { "/api/owner/\(id)/" }

    var body: some View {
        DeskPage(title: desk.heard.value?.cafe.name ?? "Ma fiche", active: active, read: { await desk.follow(api) }) {
            OwnerHead(id: id, cafe: desk.heard.value?.cafe, store: router.store)
        } content: {
            DeskGate(desk: desk, guest: "Connecte-toi avec le compte qui gère ton café.", absent: ("Fiche introuvable", "Ce compte ne gère pas cette fiche.")) { owner in
                VStack(alignment: .leading, spacing: T.s5) {
                    Button { Haptic.action(); router.go("/fr/proprietaire/") } label: { Label("Valider un bon", kit: .checkCircle) }.buttonStyle(ActStyle(main: true)) // au comptoir, devant le client : le premier geste
                    OwnerPending(pending: owner.pending)
                    if !waiting(owner).isEmpty { OwnerReviews(title: "Avis sans réponse", reviews: Array(waiting(owner).prefix(2))) { form = .reply($0) } }
                    SiteRow(title: "Voir la fiche publique", kit: .eye, path: owner.cafe.url)
                    OwnerHours(owner: owner) { form = .hours } special: { form = .special }
                    OwnerFacts(cafe: owner.cafe) { form = .infos }
                    DeskGroup(title: "Photos", note: "Vérifiées avant d’être publiées.") { Button { form = .photo } label: { Label("Proposer une photo", kit: .camera) }.buttonStyle(ActStyle()).padding(.top, T.s2) }
                    OwnerReviews(title: "Avis", reviews: Array(waiting(owner).dropFirst(2)) + owner.reviews.filter { $0.reply != nil }, none: owner.reviews.isEmpty) { form = .reply($0) }
                }
                .sheet(item: $form) { form in // dans le contenu protégé : une session finie ferme aussi la feuille ; et sur la pile entière, toujours là
                    Group {
                        switch form {
                        case .hours: HoursForm(desk: desk, api: api, owner: owner)
                        case .special: SpecialForm(desk: desk, api: api)
                        case .infos: InfosForm(desk: desk, api: api, owner: owner)
                        case .photo: PhotoForm(desk: desk, api: api, name: owner.cafe.name)
                        case .reply(let review): ReplyForm(desk: desk, review: review)
                        }
                    }
                    .environmentObject(router)
                }
            }
        }
    }
}

/// Le café, tel que ses clients le voient dans la liste : son nom, son adresse, son tirage scotché à droite.
private struct OwnerHead: View {
    let id: String
    let cafe: OwnerCafe.Facts?
    @ObservedObject var store: ExploreStore
    var body: some View {
        let known = store.cafes.first { $0.id == id }
        if let photo = known?.photo {
            ShortHead(title: cafe?.name ?? known?.name ?? "Ma fiche", detail: cafe?.address, side: 104) {
                PrintedPhoto(photo, key: known?.slug ?? id, width: 320, ratio: nil).taped(3).frame(width: 96, height: 120).offset(y: 14).accessibilityHidden(true)
            }
        } else { ShortHead(title: cafe?.name ?? known?.name ?? "Ma fiche", detail: cafe?.address) }
    }
}

/// Ce qui attend d'abord : les avis que personne n'a encore eus en réponse.
private func waiting(_ owner: OwnerCafe) -> [OwnerCafe.Review] { owner.reviews.filter { $0.reply == nil } }

private enum OwnerForm: Identifiable {
    case hours, special, infos, photo, reply(OwnerCafe.Review)
    var id: String { switch self { case .hours: "horaires"; case .special: "jour"; case .infos: "infos"; case .photo: "photo"; case .reply(let r): r.id } }
}

private struct OwnerPending: View {
    let pending: OwnerCafe.Pending
    private var lines: [String] {
        [pending.name.map { "Nouveau nom\u{00A0}: \($0)" }, pending.address.map { "Nouvelle adresse\u{00A0}: \($0)" }, pending.photos > 0 ? plural(pending.photos, "photo", "photos") : nil].compactMap { $0 }
    }
    var body: some View {
        if !lines.isEmpty { DeskGroup(title: "En cours de vérification") { ForEach(lines, id: \.self) { Label($0, kit: .clock).font(.body).foregroundStyle(T.cobalt).padding(.vertical, T.s2).fixedSize(horizontal: false, vertical: true) } } }
    }
}

/// Les sept jours d'une semaine, lisibles d'un coup d'œil. `old` : ce qui change est marqué, avec l'ancien horaire.
private struct WeekLines: View {
    let week: Week
    var old: Week?
    var body: some View {
        VStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { d in
                let changed = old.map { week.changed(d, from: $0) } ?? false
                HStack(alignment: .firstTextBaseline, spacing: T.s3) {
                    Text(Heure.jours[d].capitalized).font(.body.weight(changed ? .bold : .regular)).frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(week.days[d].map(Slot.said) ?? "Pas rempli").font(.body.weight(changed ? .bold : .regular).monospacedDigit())
                        if changed, let was = old?.days[d] { Text("Avant\u{00A0}: \(Slot.said(was))").font(.footnote).foregroundStyle(T.muted) }
                    }
                    .multilineTextAlignment(.trailing)
                }
                .foregroundStyle(T.cobalt).padding(.vertical, T.s2).overlay(alignment: .top) { if d > 0 { Hairline() } }.accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, T.s4).padding(.vertical, T.s2).background(T.paperHi).overlay(alignment: .top) { T.cobalt.frame(height: 4) } // l'écriteau de la porte
    }
}

private struct OwnerHours: View {
    let owner: OwnerCafe
    let edit: () -> Void
    let special: () -> Void
    var body: some View {
        DeskGroup(title: "Horaires habituels") {
            if owner.hours.isEmpty { Text("Pas encore d’horaires sur ta fiche.").font(.body).foregroundStyle(T.cobalt) } else { WeekLines(week: owner.week) }
            Button("Changer les horaires", action: edit).buttonStyle(ActStyle()).padding(.top, T.s3)
        }
        DeskGroup(title: "Jour férié, congés, fermeture", note: "Affiché sur la fiche jusqu’à la date passée.") {
            ForEach(owner.exceptions, id: \.date) { e in
                VStack(alignment: .leading, spacing: 2) { Text(Jour.full(e.date)).font(.body.bold()); Text(e.said).font(.subheadline) }
                    .foregroundStyle(T.cobalt).padding(.vertical, T.s2).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }.accessibilityElement(children: .combine)
            }
            Button("Annoncer un jour", action: special).buttonStyle(ActStyle()).padding(.top, T.s3)
        }
    }
}

private struct OwnerFacts: View {
    let cafe: OwnerCafe.Facts
    let edit: () -> Void
    var body: some View {
        DeskGroup(title: "Coordonnées") {
            ForEach([("Téléphone", cafe.phone), ("Site", cafe.website), ("Instagram", cafe.instagram), ("Facebook", cafe.facebook)], id: \.0) { label, value in
                DeskFact(label: label, text: value.map(OwnerCafe.short) ?? "Pas renseigné")
            }
            Button("Changer les coordonnées", action: edit).buttonStyle(ActStyle()).padding(.top, T.s3)
        }
    }
}

private struct OwnerReviews: View {
    let title: String
    let reviews: [OwnerCafe.Review]
    var none = false
    let reply: (OwnerCafe.Review) -> Void
    var body: some View {
        if none || !reviews.isEmpty { group }
    }
    private var group: some View {
        DeskGroup(title: title) {
            if none { Text("Aucun avis.").font(.body).foregroundStyle(T.muted) }
            ForEach(reviews) { r in
                VStack(alignment: .leading, spacing: T.s2) {
                    Text("«\u{00A0}\(r.body)\u{00A0}»").font(r.reply == nil ? .title3.weight(.semibold) : .body) // sa voix d'abord, en grand tant qu'elle attend
                    Text(r.author).font(.subheadline.bold()).foregroundStyle(T.muted)
                    if let said = r.reply { Text("Ta réponse").font(.footnote.bold()).foregroundStyle(T.muted); Text(said).font(.body) } else { Button("Répondre") { reply(r) }.buttonStyle(SmallAct()).padding(.top, T.s1).accessibilityLabel("Répondre à \(r.author)") }
                }
                .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
            }
        }
    }
}

// MARK: Les feuilles

/// Un envoi de l'espace gérant : la feuille ne se ferme que si le site a dit oui.
@MainActor private func save(_ desk: Desk<OwnerCafe>, _ path: String, _ fields: FormFields, file: FormFile? = nil, done: String? = nil, unless: ((OwnerCafe) -> String?)? = nil, kept: ((inout OwnerCafe) -> Void)? = nil, dismiss: DismissAction) async -> Fault? {
    guard let (sent, body) = await desk.send(path, fields, file: file, unless: unless, kept: kept) else { return nil }
    switch sent {
    case .done:
        Haptic.success(); dismiss()
        AppRouter.shared.say(done ?? (body["pending"] as? Bool == true ? "Merci\u{00A0}! Nous vérifions ce changement avant de le publier." : "C’est enregistré, la fiche publique est à jour."))
        return nil
    case .refused(let text), .confirm(let text): return Fault(text)
    case .signIn: return nil
    case .unknown: return Fault(Sent.lost)
    }
}

/// La semaine se remplace entière : on la montre donc entière, avec ce qui change, avant de l'envoyer.
private struct HoursForm: View {
    @ObservedObject var desk: Desk<OwnerCafe>
    let api: String
    /// La fiche telle qu'à l'ouverture : l'écran derrière se relit, pas ce que la personne a sous les yeux.
    @State private var old: Week
    @State private var seen: String?
    @State private var week: Week
    @State private var review = false
    @State private var fault: Fault?
    @Environment(\.dismiss) private var dismiss
    init(desk: Desk<OwnerCafe>, api: String, owner: OwnerCafe) { self.desk = desk; self.api = api; _old = State(initialValue: owner.week); _seen = State(initialValue: owner.seen?.hours); _week = State(initialValue: owner.week) }

    var body: some View {
        FormSheet(title: review ? "Ta semaine" : "Horaires habituels", button: review ? "Publier cette semaine" : "Relire la semaine", busy: desk.sending, dirty: dirty, fault: $fault, filled: week, send: next) {
            if review {
                VStack(alignment: .leading, spacing: T.s5) {
                    Text("Ces sept jours remplacent tout ce qui est en ligne.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    WeekLines(week: week, old: old)
                    Button("Corriger") { review = false; fault = nil }.buttonStyle(ActStyle()).disabled(desk.sending)
                }
                .transition(.nextStep)
            } else {
                VStack(spacing: 0) { ForEach(0..<7, id: \.self) { d in DayEditor(day: d, slots: $week.days[d]) } }.transition(.nextStep)
            }
        }
    }
    private var dirty: Bool { week != old }
    private func next() {
        fault = week.faulty.map { Fault($0.why, at: Heure.jours[$0.day].capitalized) } ?? (week == old ? Fault("Rien n’a changé.") : nil)
        guard fault == nil else { return }
        guard review else { review = true; return }
        Task { fault = await save(desk, api, week.fields + (seen.map { [("vu", $0)] } ?? []), unless: { [old] in $0.week.moved(since: old) }, dismiss: dismiss) }
    }
}

private struct SpecialForm: View {
    @ObservedObject var desk: Desk<OwnerCafe>
    let api: String
    private static func blank() -> SpecialDay { SpecialDay(day: Heure.key(Date())) }
    @State private var old = blank()
    @State private var form = blank()
    @State private var fault: Fault?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        FormSheet(title: "Annoncer un jour", button: "Publier ce jour", busy: desk.sending, dirty: dirty, fault: $fault, filled: form, send: send) {
            DayPicker(label: "Date", key: $form.day, from: Cafe.calendar.startOfDay(for: Date()))
            Choices(label: "Ce jour-là", items: [(true, "Fermé"), (false, "Ouvert")], on: $form.closed)
            if form.closed == false { VStack(alignment: .leading, spacing: 0) { SlotEditor(slot: $form.slot) } }
            DeskField(label: "Précision, facultative", hint: "Congés de fin d’année", text: $form.note, limit: 140)
        }
    }
    private var dirty: Bool { form != old }
    private func send() {
        fault = form.problem.map { Fault($0, at: "Ce jour-là") }
        guard fault == nil else { return }
        Task { fault = await save(desk, api, form.fields, dismiss: dismiss) }
    }
}

private struct InfosForm: View {
    @ObservedObject var desk: Desk<OwnerCafe>
    let api: String
    @State private var old: OwnerInfos
    @State private var seen: String?
    @State private var infos: OwnerInfos
    @State private var fault: Fault?
    @Environment(\.dismiss) private var dismiss
    init(desk: Desk<OwnerCafe>, api: String, owner: OwnerCafe) { self.desk = desk; self.api = api; let now = OwnerInfos(owner.cafe); _old = State(initialValue: now); _seen = State(initialValue: owner.seen?.infos); _infos = State(initialValue: now) }
    var body: some View {
        FormSheet(title: "Coordonnées", button: "Enregistrer", busy: desk.sending, dirty: dirty, fault: $fault, filled: infos, send: send) {
            DeskField(label: "Téléphone", text: $infos.phone, keyboard: .phonePad, content: .telephoneNumber)
            DeskField(label: "Site", hint: "https://", text: $infos.website, keyboard: .URL, content: .URL)
            DeskField(label: "Instagram", hint: "https://", text: $infos.instagram, keyboard: .URL)
            DeskField(label: "Facebook", hint: "https://", text: $infos.facebook, keyboard: .URL)
            Text("Le nom et l’adresse sont vérifiés avant d’être publiés.").font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            DeskField(label: "Nom", text: $infos.name)
            DeskField(label: "Adresse", text: $infos.address, content: .fullStreetAddress)
        }
    }
    private var dirty: Bool { infos != old }
    private func send() {
        let fields = infos.fields(since: old)
        fault = infos.problem.map { Fault($0, at: infos.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Nom" : "Adresse") } ?? (fields.isEmpty ? Fault("Rien n’a changé.") : nil)
        guard fault == nil else { return }
        Task { fault = await save(desk, api, fields + (seen.map { [("vu", $0)] } ?? []), unless: { [old] in OwnerInfos($0.cafe).moved(since: old) }, dismiss: dismiss) }
    }
}

private struct PhotoForm: View {
    @ObservedObject var desk: Desk<OwnerCafe>
    let api: String
    let name: String
    @State private var item: PhotosPickerItem?
    @State private var photo: Data?
    @State private var loading = false
    @State private var credit = ""
    @State private var rights = false
    @State private var fault: Fault?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        FormSheet(title: "Proposer une photo", detail: name, button: "Envoyer la photo", busy: desk.sending, dirty: dirty, fault: $fault, filled: [credit, "\(rights)"], send: send) {
            if let photo { Thumb(data: photo, whole: 320) }
            PhotosPicker(selection: $item, matching: .images) { Label(photo == nil ? "Choisir une photo" : "Changer de photo", kit: .camera) }.buttonStyle(ActStyle(busy: loading)).disabled(desk.sending).accessibilityLabel(loading ? "Chargement" : photo == nil ? "Choisir une photo" : "Changer de photo").modifier(FaultMark(label: Self.pick))
            DeskField(label: "Crédit affiché, facultatif", hint: name, text: $credit, limit: 120)
            Pledge(text: Self.pledge, on: $rights)
        }
        .task(id: item) {
            guard let item else { return }
            loading = true; fault = nil
            let got = await Shot.load(item)
            guard !Task.isCancelled else { return }
            photo = got; loading = false
            if got == nil { fault = Fault("Cette photo n’a pas pu être lue. Choisis-en une autre.", at: Self.pick) }
        }
    }
    private static let pick = "photo", pledge = "J’ai les droits sur cette photo, et les personnes reconnaissables sont d’accord."
    private var dirty: Bool { photo != nil || loading || !credit.isEmpty }
    private func send() {
        fault = photo == nil ? Fault("Choisis une photo.", at: Self.pick) : !rights ? Fault("Confirme que tu as les droits sur la photo.", at: Self.pledge) : nil
        guard fault == nil else { return }
        Task { fault = await save(desk, api, [("section", "photo"), ("rights", "on")] + (credit.isEmpty ? [] : [("credit", credit)]), file: FormFile(field: "photo", name: "photo.jpg", type: "image/jpeg", data: photo!), dismiss: dismiss) }
    }
}

private struct ReplyForm: View {
    @ObservedObject var desk: Desk<OwnerCafe>
    let review: OwnerCafe.Review
    @State private var text = ""
    @State private var asking = false
    @State private var fault: Fault?
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        FormSheet(title: "Répondre", detail: review.author, button: "Publier la réponse", busy: desk.sending, dirty: !text.isEmpty, fault: $fault, filled: text, send: { if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { fault = Fault("Écris ta réponse.", at: "Ta réponse") } else { fault = nil; asking = true } }) {
            Text("«\u{00A0}\(review.body)\u{00A0}»").font(.title3.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            TextArea(label: "Ta réponse", text: $text, limit: 500)
        }
        .alert("Publier ta réponse\u{00A0}?", isPresented: $asking) {
            Button("Publier") { Task { fault = await save(desk, "/api/reviews/\(review.id)/reply/", [("body", text)], done: "Réponse publiée.", kept: { [text] in $0.answered(review.id, text) }, dismiss: dismiss) } }
            Button("Relire", role: .cancel) {}
        } message: { Text("Une seule réponse par avis. Tout le monde la verra.") }
    }
}
