import PhotosUI
import SwiftUI

// Les pièces des feuilles d'écriture : le cadre, un texte, une date, une heure, des pastilles, une photo.

/// Le cadre : titre dans la page, « Fermer » en haut, l'action principale toujours en bas. Fermer ne perd rien.
struct WriteFrame<Content: View, Foot: View>: View {
    let title: String
    var detail: String?
    /// Un champ à revoir : la phrase s'y affiche, et l'écran y va.
    var fault: Fault?
    @ViewBuilder let content: Content
    @ViewBuilder let foot: Foot
    @Environment(\.dismiss) private var dismiss
    /// Un formulaire court : son titre est dans la barre, comme sur un écran compact (PageBar).
    @Environment(\.compactPage) private var compact
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: T.s5) {
                    VStack(alignment: .leading, spacing: T.s1) {
                        if !compact { PosterText(text: title, font: .poster).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader) }
                        if let detail { Text(detail).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                    }
                    content
                }
                .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s5).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively).modifier(FaultScroll(fault: .constant(fault), filled: 0)) // la feuille l'efface : elle seule sait ce qu'un brouillon a d'écrit
            .safeAreaInset(edge: .bottom, spacing: 0) { WriteFoot(model: router.write) { foot } }
            .background(T.crema.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() }.font(.body.bold()) }
                if compact { ToolbarItem(placement: .principal) { Text(title.poster).font(.barTitle).foregroundStyle(T.cobalt).lineLimit(1).minimumScaleFactor(0.7).accessibilityLabel(title).accessibilityAddTraits(.isHeader) } }
            }
            .toolbarBackground(T.crema, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(T.cobalt).presentationDetents([.large]).presentationDragIndicator(.visible)
    }
}

/// Le bas d'une feuille : ce qui a coincé, l'avancée d'une photo et son annulation, puis l'action.
struct WriteFoot<Actions: View>: View {
    @ObservedObject var model: WriteModel
    @ViewBuilder let actions: Actions
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            if let problem = model.problem { Problem(text: problem) }
            if let n = model.progress {
                HStack(spacing: T.s3) {
                    ProgressView(value: n) { Text(n < 1 ? "Envoi de la photo" : "Photo reçue, le site l’enregistre").font(.subheadline.bold()).foregroundStyle(T.cobalt) }.tint(T.cobalt)
                    if n < 1 { Button("Annuler") { model.cancel() }.buttonStyle(SmallAct()).accessibilityLabel("Annuler l’envoi") }
                }
            }
            actions.disabled(model.busy)
        }
        .onReceive(model.$drafts.dropFirst()) { _ in if !model.busy, model.problem != nil { model.warn(nil) } } // on corrige : l'erreur s'efface
        .padding(.horizontal, T.s4).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading)
        .background(T.crema).overlay(alignment: .top) { GeometryReader { g in if g.size.height > T.s3 * 2 { PaperEdge() } } } // sans action, pas de coupe
    }
}

/// L'action principale : son nom, ou l'attente.
struct SendButton: View {
    let title: String
    let busy: Bool
    var enabled = true
    let act: () -> Void
    var body: some View {
        Button(action: act) { ZStack { Text(title).opacity(busy ? 0 : 1); if busy { ProgressView().tint(T.cobalt) } } }
            .buttonStyle(ActStyle(main: true)).disabled(!enabled || busy).accessibilityLabel(busy ? "Envoi en cours" : title)
    }
}

/// Une partie d'un formulaire.
struct WritePart<Content: View>: View {
    let title: String
    var hint: String?
    var optional = false
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            (Text(title).bold() + Text(optional ? "  facultatif" : "").foregroundColor(T.muted)).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            content
            if let hint { FineText(text: hint) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).modifier(FaultMark(label: title))
    }
}
struct FineText: View {
    let text: String
    var body: some View { Text(text).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
}

/// Un texte de plusieurs lignes, borné comme sur le site.
struct WordsField: View {
    let label, prompt: String
    @Binding var text: String
    let max: Int
    var lines = 4
    @FocusState private var focused: Bool
    var body: some View {
        TextField("", text: $text, prompt: Text(prompt).foregroundColor(T.muted), axis: .vertical)
            .lineLimit(lines...12).font(.body).foregroundStyle(T.cobalt).focused($focused).accessibilityLabel(label)
            .padding(T.s3).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 20).fill(T.paperHi)).overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(T.cobalt, lineWidth: focused ? 2 : T.stroke))
            .contentShape(Rectangle()).onTapGesture { focused = true }
            .onChange(of: text) { if $0.utf16.count > max { text = String(decoding: $0.utf16.prefix(max), as: UTF16.self) } }
    }
}

/// Une ligne de texte, dans la pilule de la maison.
struct LineField: View {
    let label: String
    var prompt = ""
    @Binding var text: String
    let max: Int
    var web = false
    @FocusState private var focused: Bool
    var body: some View {
        Field(label: label, focused: focused) {
            TextField("", text: $text, prompt: Text(prompt).foregroundColor(T.muted)).focused($focused).autocorrectionDisabled().submitLabel(.done)
                .keyboardType(web ? .URL : .default).textInputAutocapitalization(web ? .never : .words)
        }
        .modifier(FaultMark(label: label))
        .onChange(of: text) { if $0.utf16.count > max { text = String(decoding: $0.utf16.prefix(max), as: UTF16.self) } }
    }
}

/// Des pastilles : une au plus, et la retoucher l'enlève si c'est permis. Rien de choisi d'avance.
struct Pills: View {
    let items: [(id: String, label: String)]
    @Binding var on: String
    var clears = false
    var body: some View {
        Flow { ForEach(items, id: \.id) { i in FilterChip(label: i.label, on: on == i.id) { on = on == i.id && clears ? "" : i.id } } }
    }
}

/// Une date, absente tant qu'on ne l'a pas demandée. Jours du site : « 2026-12-28 », à Bruxelles.
struct DayPick: View {
    let label: String
    @Binding var day: String
    let from: String, to: String
    var start: String?
    var clears = true
    var body: some View {
        PickLine(label: label, empty: day.isEmpty, choose: { day = min(max(start ?? Heure.key(Clock.now()), from), to) }, clear: clears ? { day = "" } : nil) {
            DatePicker(label, selection: Binding(get: { Heure.date(day) ?? Clock.now() }, set: { day = Heure.key($0) }), in: (Heure.date(from) ?? .distantPast)...(Heure.date(to) ?? .distantFuture), displayedComponents: .date)
        }
        .modifier(FaultMark(label: label))
    }
}
/// Une heure, « 08:30 » pour le site.
struct TimePick: View {
    let label: String
    @Binding var time: String
    var body: some View {
        PickLine(label: label, empty: time.isEmpty, choose: { time = "08:00" }, clear: nil) {
            DatePicker(label, selection: Binding(get: { Self.date(time) }, set: { time = Self.text($0) }), displayedComponents: .hourAndMinute)
        }
    }
    private static func date(_ t: String) -> Date {
        let m = Heure.minutes(t) ?? 480
        return Cafe.calendar.date(from: DateComponents(year: 2026, month: 1, day: 5, hour: m / 60, minute: m % 60)) ?? Date()
    }
    private static func text(_ d: Date) -> String { let c = Cafe.calendar.dateComponents([.hour, .minute], from: d); return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0) }
}
private struct PickLine<Picker: View>: View {
    let label: String, empty: Bool
    let choose: () -> Void, clear: (() -> Void)?
    @ViewBuilder let picker: Picker
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s2))
        line {
            Text(label).font(.body).foregroundStyle(T.cobalt).accessibilityHidden(true)
            if !size.isAccessibilitySize { Spacer(minLength: T.s2) }
            if empty { Button("Choisir") { Haptic.choice(); choose() }.buttonStyle(SmallAct()).accessibilityLabel("Choisir, \(label)") } else {
                picker.labelsHidden().environment(\.timeZone, Cafe.calendar.timeZone).environment(\.calendar, Cafe.calendar).environment(\.locale, Locale(identifier: "fr_BE"))
                if let clear { Button { Haptic.choice(); clear() } label: { Image(systemName: "xmark").font(.subheadline.bold()).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }.buttonStyle(PressStyle()).accessibilityLabel("Retirer, \(label)") }
            }
        }
        .frame(minHeight: T.tap)
    }
}

/// Une photo, par le sélecteur du système : il ne donne à l'app que l'image choisie, sans autorisation. Elle est redessinée tout de suite (PhotoPrep).
struct PhotoField: View {
    let title: String
    @Binding var photo: Data?
    @ObservedObject var model: WriteModel
    @State private var item: PhotosPickerItem?
    @State private var working = false
    @State private var bad = false
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if let photo { Thumb(data: photo) }
            HStack(spacing: T.s2) {
                PhotosPicker(selection: $item, matching: .images) { Label(working ? "Préparation…" : photo == nil ? title : "Changer", systemImage: "photo") }.buttonStyle(SmallAct()).disabled(working)
                if photo != nil { Button("Retirer") { photo = nil }.buttonStyle(SmallAct()).accessibilityLabel("Retirer la photo choisie") }
            }
            if bad { Problem(text: "Cette photo n’a pas pu être préparée. Essaie-en une autre.") }
        }
        .task(id: item) {
            guard let picked = item else { return }
            working = true; bad = false
            let mine = model.life
            let ready = await Self.prepare(picked)
            guard !Task.isCancelled, mine == model.life else { return } // le membre a changé : sa photo ne rejoint pas un autre brouillon
            working = false; bad = ready == nil; item = nil // la même photo peut se rechoisir
            if let ready { photo = ready }
        }
    }
    private static func prepare(_ item: PhotosPickerItem) async -> Data? {
        guard let raw = try? await item.loadTransferable(type: Data.self) else { return nil }
        return await Task.detached(priority: .userInitiated) { PhotoPrep.jpeg(raw) }.value
    }
}
/// L'image choisie, décodée une fois. `whole` : entière, dans cette hauteur ; sinon une bande recadrée.
struct Thumb: View {
    let data: Data
    var whole: CGFloat?
    var label = "Photo choisie"
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let whole { if let image { Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: whole) } else { Color.clear.frame(height: whole) } }
            else { T.paperLo.frame(maxWidth: .infinity).frame(height: 180).overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }.clipped() }
        }
            .task(id: data) { image = UIImage(data: data) }
            .accessibilityElement().accessibilityLabel(label).accessibilityAddTraits(.isImage)
    }
}

/// « C'est fait » : ce que le site a confirmé, et rien d'autre à faire que fermer.
struct WriteDone: View {
    let title, text: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        StateMessage(title: title, text: text) { Button("Terminé") { dismiss() }.buttonStyle(ActStyle(main: true)) }
            .padding(.top, T.s6).onAppear { UIAccessibility.post(notification: .announcement, argument: title) }
    }
}

/// La feuille demandée.
struct WriteSheet: View {
    let what: Writing
    @ObservedObject var model: WriteModel
    var body: some View {
        switch what {
        case .visit(let id): VisitSheet(id: id, model: model)
        case .review(let spot): ReviewSheet(spot: spot, model: model)
        case .about(let spot, let review, let author): AboutReviewSheet(what: what, spot: spot, review: review, author: author, model: model)
        case .propose(let cafe, let kind, let day): ProposeSheet(what: what, cafe: cafe, kind: kind, day: day, model: model)
        }
    }
}
