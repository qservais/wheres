import PhotosUI
import SwiftUI

// Les pièces des feuilles d'écriture. Un formulaire est une page de carnet : une tête Praline courte, des champs de papier soulignés au Cobalt, une
// photo qu'on glisse dans un cadre en pointillés, et l'action dans la capsule. L'espace gérant et la Gestion prennent les mêmes (App/Manage/).

// MARK: La tête

/// La tête courte d'un formulaire ou d'un outil. Son titre a la même taille partout : il passe à la ligne, il ne s'étire pas.
/// À droite, un dessin ou un tirage de `side` ; il descend d'une ligne quand le titre a besoin de la largeur, et s'efface en très grand texte.
struct ShortHead<Art: View>: View {
    let title: String
    var detail: String?
    var side: CGFloat = 0
    /// Du haut de la page au titre : la place des commandes.
    var top: CGFloat = 72
    @ViewBuilder let art: Art
    private let wide = UIScreen.main.bounds.width
    @Environment(\.dynamicTypeSize) private var type
    /// La taille des titres de formulaire.
    static var size: CGFloat { 36 }
    /// Le dessin mord sur la marge de droite, comme sur l'affiche.
    private static var over: CGFloat { 10 }
    /// Sous un titre large, il se tasse : la tête ne mange pas les champs.
    private var low: CGFloat { min(side, 96) }
    /// La coupe, et si le dessin tient à côté : une ligne de plus vaut mieux qu'une tête plus haute, jamais une lettre plus petite.
    private func fold(_ room: CGFloat) -> (cut: HouseCut, beside: Bool) {
        let full = HouseCut(title, width: room, size: Self.size)
        guard side > 0 else { return (full, false) }
        let left = room - side + Self.over
        if full.widest <= left { return (full, true) }
        let slim = HouseCut(title, width: left, size: Self.size)
        return slim.size == Self.size ? (slim, true) : (full, false)
    }

    var body: some View {
        let (cut, beside) = fold(wide - T.s4 * 2)
        VStack(alignment: .leading, spacing: T.s3) {
            if type.isAccessibilitySize { PosterFit(title, tone: .praline, cap: 48); words }
            else if beside {
                HStack(alignment: .bottom, spacing: 0) {
                    VStack(alignment: .leading, spacing: T.s3) { name(cut); words }.padding(.bottom, T.s5)
                    Spacer(minLength: 0)
                    art.frame(width: side).padding(.trailing, -Self.over)
                }
            } else {
                name(cut)
                if side > 0 { HStack(alignment: .bottom, spacing: T.s3) { words.padding(.bottom, T.s5); Spacer(minLength: 0); art.frame(width: low).padding(.trailing, -Self.over) } } else { words }
            }
        }
        .padding(.top, type.isAccessibilitySize ? top + T.s2 : top).padding(.horizontal, T.s4).padding(.bottom, side > 0 && !type.isAccessibilitySize ? 10 : T.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Tone.praline.ground.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed("formulaire"))) }
        .background(alignment: .top) { Tone.praline.ground.frame(height: 600).offset(y: -590).accessibilityHidden(true) } // tirée vers le bas, la page reste Praline
        .zIndex(1)
    }
    private func name(_ cut: HouseCut) -> some View {
        PosterFit(cut.text, tone: .praline, cap: cut.size, lines: 1...1).frame(width: cut.widest, alignment: .leading).id(title)
            .accessibilityLabel(title) // la coupe est en capitales : VoiceOver lit le titre écrit
    }
    @ViewBuilder private var words: some View {
        if let detail, !detail.isEmpty { Text(detail).font(.subheadline.weight(.semibold)).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true) }
    }
}
extension ShortHead where Art == GrainView {
    init(title: String, detail: String? = nil, pose: GrainPose, side: CGFloat = 122, top: CGFloat = 72) { self.init(title: title, detail: detail, side: side, top: top) { GrainView(pose) } }
}
extension ShortHead where Art == EmptyView {
    init(title: String, detail: String? = nil, top: CGFloat = 72) { self.init(title: title, detail: detail, side: 0, top: top) { EmptyView() } }
}

/// La coupe d'un titre à taille fixe, connue avant de le dessiner : on sait alors si un dessin tient à côté.
struct HouseCut {
    /// Un retour à la ligne par ligne.
    let text: String
    let size: CGFloat, widest: CGFloat
    init(_ title: String, width: CGFloat, size: CGFloat) {
        let font = UIFont(name: "BowlbyOne-Regular", size: 100) ?? .systemFont(ofSize: 100, weight: .black)
        let measure: (String) -> CGFloat = { ($0 as NSString).size(withAttributes: [.font: font]).width / 100 }
        let lines = PosterCut.flow(title, width: max(width, 1), size: size, measure: measure)
        let widths: [CGFloat] = lines.map { measure($0.text) * $0.size }
        text = lines.map(\.text).joined(separator: "\n")
        self.size = lines.first?.size ?? size
        widest = min(width, (widths.max() ?? 0).rounded(.up) + 1)
    }
}

// MARK: La page

/// La feuille d'un formulaire : sa tête, ce qu'on remplit, la croix à gauche. Quand la tête a défilé, son titre revient sur une plaque.
struct FormPage<Head: View, Content: View>: View {
    let title: String
    /// L'étape : quand elle change, la page se rouvre en haut et la suite se découvre.
    var step = ""
    /// Une scène entière, à la place de la tête et des champs.
    var bare = false
    /// Ce que dit la croix.
    var leave = "Fermer"
    /// L'envoi est parti : on ne ferme pas.
    var locked = false
    let close: () -> Void
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @State private var past = false
    @Environment(\.accessibilityReduceMotion) private var still
    private static var space: String { "formulaire" }
    private static var start: String { "formulaire-haut" }

    var body: some View {
        ScrollViewReader { roll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !bare { head.background { mark } }
                    VStack(alignment: .leading, spacing: T.s5) { content }
                        .animation(still ? nil : Motion.unveil, value: step) // avant les marges : une scène entière prend sa largeur d'un coup, son titre ne se recoupe pas en route
                        .padding(.horizontal, bare ? 0 : T.s4).padding(.top, bare ? 0 : T.s5).padding(.bottom, T.s5)
                }
                .frame(maxWidth: .infinity, alignment: .leading).id(Self.start)
                .background(alignment: .top) { if bare { Tone.praline.ground.frame(height: 600).offset(y: -590).accessibilityHidden(true) } }
            }
            .coordinateSpace(name: Self.space)
            .onPreferenceChange(HeadPast.self) { if $0 != past { past = $0 } }
            .onChange(of: step) { _ in roll.scrollTo(Self.start, anchor: .top) }
        }
        .scrollDismissesKeyboard(.interactively)
        .overlay(alignment: .top) { chrome }
        .background(T.crema.ignoresSafeArea())
        .accessibilityAction(.escape) { if !locked { close() } }
        .tint(T.cobalt)
        .presentationDetents([.large]).presentationDragIndicator(.hidden).squareSheet()
    }
    private var mark: some View {
        GeometryReader { g in Color.clear.preference(key: HeadPast.self, value: g.frame(in: .named(Self.space)).maxY < 64) }.accessibilityHidden(true)
    }
    private var chrome: some View {
        ZStack(alignment: .top) {
            SheetHandle().padding(.top, T.s2)
            HStack(spacing: 11) {
                CloseCut(act: close).disabled(locked)
                    .accessibilityElement(children: .ignore).accessibilityLabel(leave).accessibilityAddTraits(.isButton).accessibilityAction { if !locked { close() } }
                TitlePlate(title, shown: past && !bare)
                    .accessibilityHidden(true) // le titre est déjà lu dans la page
                Spacer(minLength: 0)
            }
            .padding(.horizontal, T.s4).padding(.top, 18)
        }
        .accessibilityElement(children: .contain).accessibilitySortPriority(1)
    }
}
private struct HeadPast: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
/// La poignée d'une feuille de la maison, à la place de la grise du système. Toujours à `T.s2` du haut ; `ink` : l'encre de l'aplat dessous.
struct SheetHandle: View {
    var ink = T.cobalt
    var body: some View { Capsule().fill(ink).frame(width: 48, height: 5).allowsHitTesting(false).accessibilityHidden(true) }
}
extension View {
    /// Le bord haut d'une feuille est net, comme une page.
    func squareSheet() -> some View { modifier(SquareTop()) }
}
private struct SquareTop: ViewModifier {
    func body(content: Content) -> some View { if #available(iOS 16.4, *) { content.presentationCornerRadius(0) } else { content } }
}

extension AnyTransition {
    /// L'étape suivante se découvre depuis le haut ; celle d'avant est déjà partie, sinon les deux se poussent.
    static var nextStep: AnyTransition { .asymmetric(insertion: .unveil(.top), removal: .identity) }
}

/// Le cadre des feuilles d'écriture : fermer ne perd rien, le brouillon attend. Ce qui a coincé et l'avancée d'une photo se lisent au-dessus de l'action.
struct WriteFrame<Content: View, Foot: View>: View {
    let title: String
    var detail: String?
    /// nil : une tête sans dessin.
    var pose: GrainPose? = .review
    /// Un champ à revoir : la phrase s'y affiche, et l'écran y va.
    var fault: Fault?
    var step = ""
    var bare = false
    @ViewBuilder let content: Content
    @ViewBuilder let foot: Foot
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var model = AppRouter.shared.write
    var body: some View {
        FormPage(title: title, step: step, bare: bare, close: { dismiss() }) {
            if let pose { ShortHead(title: title, detail: detail, pose: pose) } else { ShortHead(title: title, detail: detail) }
        } content: { content }
            .modifier(FaultScroll(fault: .constant(fault), filled: 0)) // la feuille l'efface : elle seule sait ce qu'un brouillon a d'écrit
            .safeAreaInset(edge: .bottom, spacing: 0) { WriteNews(model: model) }
            .actionFooter(paper: T.crema) { foot.disabled(model.busy) }
            .environment(\.shellTab, nil)
    }
}

/// Les emplacements d'un formulaire qui se charge, sous sa vraie tête.
struct FormWaiting: View {
    var label = "Chargement"
    /// La tête n'a pas de mascotte : celle qui marche peut passer. Jamais deux à la fois.
    var walks = false
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            ForEach([96, 64, 128], id: \.self) { (w: Int) in
                VStack(alignment: .leading, spacing: T.s2) { EmptyLine(width: CGFloat(w)); EmptySlot(.rect).frame(height: PaperBox<EmptyView>.tall) }
            }
            if walks { Waiting(label: label).frame(height: 150).accessibilityHidden(true) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(label)
    }
}

// MARK: Ce qui se passe

/// Ce qui a coincé, puis l'avancée d'une photo et son annulation.
private struct WriteState: View {
    @ObservedObject var model: WriteModel
    var body: some View {
        if let problem = model.problem { Problem(text: problem) }
        if let n = model.progress {
            HStack(spacing: T.s3) {
                SendTrack(label: n < 1 ? "Envoi de la photo" : "Photo reçue, le site l’enregistre", share: n)
                if n < 1 { Button("Annuler") { model.cancel() }.buttonStyle(SmallAct()).accessibilityLabel("Annuler l’envoi") }
            }
        }
    }
}
/// L'avancée d'un envoi : une piste à bords nets, que l'encre remplit. Le pourcentage est pour VoiceOver seulement.
private struct SendTrack: View {
    let label: String, share: Double
    @Environment(\.accessibilityReduceMotion) private var still
    private var part: Double { min(1, max(0, share)) }
    var body: some View {
        VStack(alignment: .leading, spacing: T.s1) {
            Text(label).font(.subheadline.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(T.paperLo).frame(height: 8)
                .overlay { Rectangle().fill(T.cobalt).scaleEffect(x: part, anchor: .leading).animation(still ? nil : Motion.change, value: part) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue("\(Int((part * 100).rounded()))\u{00A0}%").accessibilityAddTraits(.updatesFrequently)
    }
}
private extension View {
    /// On corrige : l'erreur s'efface.
    func clearing(_ model: WriteModel) -> some View { onReceive(model.$drafts.dropFirst()) { _ in if !model.busy, model.problem != nil { model.warn(nil) } } }
}

/// Un billet posé au-dessus de la capsule : la même phrase, au même endroit, sur tous les formulaires.
private struct WriteNews: View {
    @ObservedObject var model: WriteModel
    @Environment(\.accessibilityReduceMotion) private var still
    private var wrong: Bool { model.problem != nil }
    var body: some View {
        VStack(spacing: 0) {
            if wrong || model.progress != nil {
                VStack(alignment: .leading, spacing: T.s3) { WriteState(model: model) }
                    .padding(T.s3).frame(maxWidth: .infinity, alignment: .leading)
                    .background(T.paperHi).overlay(alignment: .top) { (wrong ? T.tomateText : T.cobalt).frame(height: 4) }
                    .padding(.horizontal, T.s4).padding(.top, T.s2)
                    .transition(.unveil(.bottom))
            }
        }
        .frame(maxWidth: .infinity).animation(still ? nil : Motion.change, value: wrong).animation(still ? nil : Motion.change, value: model.progress != nil)
        .clearing(model)
    }
}

/// Le bas d'un écran qui n'a pas de capsule (Remplir mon passeport) : les mêmes nouvelles, puis ses actions, sur la page.
struct WriteFoot<Actions: View>: View {
    @ObservedObject var model: WriteModel
    @ViewBuilder let actions: Actions
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            WriteState(model: model)
            actions.disabled(model.busy)
        }
        .clearing(model)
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
        Button(title, action: act).buttonStyle(ActStyle(main: true, busy: busy)).disabled(!enabled || busy).accessibilityLabel(busy ? "Envoi en cours" : title)
    }
}

// MARK: Les parties et les champs

/// Une partie d'un formulaire.
struct WritePart<Content: View>: View {
    let title: String
    var hint: String?
    var optional = false
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PartName(title: title, optional: optional)
            content
            if let hint { FineText(text: hint) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).modifier(FaultMark(label: title))
    }
}
private struct PartName: View {
    let title: String
    var optional = false
    var body: some View {
        (Text(title).bold() + Text(optional ? "  facultatif" : "").foregroundColor(T.muted)).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}
struct FineText: View {
    let text: String
    var body: some View { Text(text).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
}

/// Le champ de la maison : un papier clair à bords nets, souligné. Le trait s'épaissit sous le doigt ; il passe en Tomate quand il manque quelque chose,
/// et la phrase le dit dessous (FaultMark).
struct PaperBox<Input: View>: View {
    static var tall: CGFloat { 52 }
    /// Le nom du champ : ce que vise une erreur.
    let label: String
    let focused: Bool
    /// Le nom se lit déjà au-dessus.
    var named = true
    @ViewBuilder let input: Input
    @Environment(\.fault) private var fault
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if named { Text(label).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true) }
            input.foregroundStyle(T.cobalt).accessibilityLabel(label)
                .padding(.horizontal, T.s3).padding(.vertical, T.s3).frame(maxWidth: .infinity, minHeight: Self.tall, alignment: .leading)
                .background(T.paperHi)
                .overlay(alignment: .bottom) { rule }
        }
    }
    private var rule: some View {
        (fault?.at == label ? T.tomateText : T.cobalt).frame(height: focused || fault?.at == label ? 4 : 2).animation(still ? nil : Motion.touch, value: focused).allowsHitTesting(false)
    }
}

/// Un texte de plusieurs lignes, borné comme sur le site.
struct WordsField: View {
    let label, prompt: String
    @Binding var text: String
    let max: Int
    var lines = 4
    @FocusState private var focused: Bool
    var body: some View {
        PaperBox(label: label, focused: focused, named: false) {
            TextField("", text: $text, prompt: Text(prompt).foregroundColor(T.muted), axis: .vertical).lineLimit(lines...12).font(.body).focused($focused)
        }
        .contentShape(Rectangle()).onTapGesture { focused = true }
        .onChange(of: text) { if $0.utf16.count > max { text = String(decoding: $0.utf16.prefix(max), as: UTF16.self) } }
    }
}

/// Une ligne de texte.
struct LineField: View {
    let label: String
    var prompt = ""
    @Binding var text: String
    let max: Int
    var web = false
    @FocusState private var focused: Bool
    var body: some View {
        PaperBox(label: label, focused: focused) {
            TextField("", text: $text, prompt: Text(prompt).foregroundColor(T.muted)).font(.body).focused($focused).autocorrectionDisabled().submitLabel(.done)
                .keyboardType(web ? .URL : .default).textInputAutocapitalization(web ? .never : .words)
        }
        .contentShape(Rectangle()).onTapGesture { focused = true }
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
                if let clear { Button { Haptic.choice(); clear() } label: { KitIcon(.close, size: 20).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }.buttonStyle(PressStyle()).accessibilityLabel("Retirer, \(label)") }
            }
        }
        .frame(minHeight: PaperBox<EmptyView>.tall)
    }
}

// MARK: La photo

/// Une photo, par le sélecteur du système : il ne donne à l'app que l'image choisie, sans autorisation. Elle est redessinée tout de suite (PhotoPrep).
/// Un cadre en pointillés l'attend ; choisie, elle s'y scotche.
struct PhotoPart: View {
    let title: String
    var hint: String?
    var optional = false
    /// Ce que dit le bouton tant qu'il n'y a pas de photo.
    let pick: String
    @Binding var photo: Data?
    @ObservedObject var model: WriteModel
    @State private var item: PhotosPickerItem?
    @State private var working = false
    @State private var bad = false
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            SideBySide(alignment: .top, gap: T.s4, stacked: T.s3) {
                frame
                VStack(alignment: .leading, spacing: T.s2) {
                    PartName(title: title, optional: optional)
                    if let hint { FineText(text: hint) }
                    Flow {
                        PhotosPicker(selection: $item, matching: .images) { Text(working ? "Préparation…" : photo == nil ? pick : "Changer") }.buttonStyle(SmallAct()).disabled(working)
                        if photo != nil { Button("Retirer") { photo = nil }.buttonStyle(SmallAct()).accessibilityLabel("Retirer la photo choisie") }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if bad { Problem(text: "Cette photo n’a pas pu être préparée. Essaie-en une autre.") }
        }
        .modifier(FaultMark(label: title))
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
    /// Le même cadre, vide ou plein. Vide, il s'ouvre aussi sous le doigt ; VoiceOver n'entend que le bouton.
    @ViewBuilder private var frame: some View {
        if let photo { ChosenPrint(data: photo) } else {
            PhotosPicker(selection: $item, matching: .images) {
                EmptySlot(.rect).overlay { if working { GrainTurn(side: 26) } else { KitIcon(.camera, size: 28) } }
                    .foregroundStyle(T.cobalt).frame(width: ChosenPrint.size.width, height: ChosenPrint.size.height).contentShape(Rectangle())
            }
            .buttonStyle(PressStyle()).disabled(working).accessibilityHidden(true)
        }
    }
    private static func prepare(_ item: PhotosPickerItem) async -> Data? {
        guard let raw = try? await item.loadTransferable(type: Data.self) else { return nil }
        return await Task.detached(priority: .userInitiated) { PhotoPrep.jpeg(raw) }.value
    }
}
/// La photo choisie, scotchée à sa place.
private struct ChosenPrint: View {
    static let size = CGSize(width: 96, height: 112)
    let data: Data
    @State private var image: UIImage?
    var body: some View {
        PrintedPhoto(image: image, ratio: nil).taped(-2).frame(width: Self.size.width, height: Self.size.height)
            .task(id: data) { image = await UIImage(data: data)?.byPreparingForDisplay() }
            .accessibilityElement(children: .ignore).accessibilityLabel("Photo choisie").accessibilityAddTraits(.isImage)
    }
}
/// L'image choisie, entière dans cette hauteur, décodée une fois : un document ou une photo qui sera publiée se vérifie en entier.
struct Thumb: View {
    let data: Data
    let whole: CGFloat
    var label = "Photo choisie"
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: whole) } else { EmptySlot(.rect).frame(maxWidth: .infinity).frame(height: whole) } }
            .task(id: data) { image = await UIImage(data: data)?.byPreparingForDisplay() }
            .accessibilityElement().accessibilityLabel(label).accessibilityAddTraits(.isImage)
    }
}

// MARK: C'est fait

/// « C'est fait » : ce que le site a confirmé, et rien d'autre à faire que fermer. Une scène entière : la feuille passe `bare`.
struct WriteDone: View {
    let title, text: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        SceneState(tone: .praline, title: title, text: text, pose: .approved, top: 76) { Button("Terminé") { dismiss() }.buttonStyle(ActStyle(main: true)) }
            .onAppear { UIAccessibility.post(notification: .announcement, argument: title) }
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
