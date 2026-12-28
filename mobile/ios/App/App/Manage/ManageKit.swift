import ImageIO
import PhotosUI
import SwiftUI

// Les champs de l'espace gérant et de la Gestion, posés sur le kit de la maison.

/// Ce qui empêche d'envoyer, et le champ concerné, par son intitulé : la phrase s'affiche dessous, et l'écran y va. Sans champ, elle est en fin de page.
struct Fault: Equatable {
    let text: String
    var at: String?
    init(_ text: String, at: String? = nil) { self.text = text; self.at = at }
}
extension EnvironmentValues { @Entry var fault: Fault? }
struct FaultMark: ViewModifier {
    let label: String
    @Environment(\.fault) private var fault
    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: T.s2) { content; if let fault, fault.at == label { Problem(text: fault.text) } }.id(label)
    }
}
/// À poser autour d'un défilement : il va au champ en cause.
struct FaultScroll: ViewModifier {
    let fault: Fault?
    static let end = "fin"
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content.environment(\.fault, fault)
                .onChange(of: fault) { now in if let now { withAnimation(still ? nil : Motion.change) { proxy.scrollTo(now.at ?? Self.end, anchor: .center) }; announce(now.text) } }
        }
    }
}
/// La phrase qui ne vise aucun champ, en fin de contenu.
struct FaultEnd: View {
    @Environment(\.fault) private var fault
    var body: some View { if let fault, fault.at == nil { Problem(text: fault.text).id(FaultScroll.end) } }
}

/// Un texte de plusieurs lignes : l'arrondi du champ, sans la pilule, qui rognerait les coins.
struct TextArea: View {
    let label: String
    var hint = ""
    @Binding var text: String
    let limit: Int
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text(label).font(.body.bold()).accessibilityHidden(true)
            TextField(hint, text: $text, axis: .vertical).lineLimit(3...8).font(.body).focused($focused).accessibilityLabel(label)
                .padding(T.s3).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22).fill(T.paperHi)).overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(T.cobalt, lineWidth: focused ? 2 : T.stroke))
            if text.count > limit - 60 { Text("\(text.count) sur \(limit)").font(.footnote.monospacedDigit()).foregroundStyle(T.muted) }
        }
        .foregroundStyle(T.cobalt).modifier(FaultMark(label: label))
        .onChange(of: text) { if $0.count > limit { text = String($0.prefix(limit)) } }
    }
}

struct DeskField: View {
    let label: String
    var hint = ""
    @Binding var text: String
    var limit = 200
    var keyboard = UIKeyboardType.default
    var content: UITextContentType?
    @FocusState private var focused: Bool
    var body: some View {
        Field(label: label, focused: focused) {
            TextField(hint, text: $text).keyboardType(keyboard).textContentType(content).focused($focused)
                .textInputAutocapitalization(keyboard == .default ? .sentences : .never).autocorrectionDisabled(keyboard != .default)
        }
        .modifier(FaultMark(label: label))
        .onChange(of: text) { if $0.count > limit { text = String($0.prefix(limit)) } }
    }
}

/// Un choix parmi quelques-uns, sans rien de présélectionné.
struct Choices<ID: Hashable>: View {
    let label: String
    let items: [(ID, String)]
    @Binding var on: ID?
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text(label).font(.body.bold()).foregroundStyle(T.cobalt)
            Flow(spacing: T.s2) { ForEach(items, id: \.0) { item in FilterChip(label: item.1, on: on == item.0) { on = item.0 } } }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(label).modifier(FaultMark(label: label))
    }
}

/// Une case à cocher avant un geste qui engage.
struct Pledge: View {
    let text: String
    @Binding var on: Bool
    var body: some View { Toggle(isOn: $on) { Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }.tint(T.cobalt).frame(minHeight: T.tap).modifier(FaultMark(label: text)) }
}

/// L'heure du café, à Bruxelles : jamais celle du téléphone, jamais d'AM/PM.
private struct HourPicker: View {
    let label: String
    @Binding var minutes: Int
    private static let day = Cafe.calendar.startOfDay(for: Date(timeIntervalSince1970: 1_750_000_000)) // un jour sans changement d'heure
    var body: some View {
        DatePicker(label, selection: Binding { Self.day.addingTimeInterval(Double(minutes % 1440) * 60) } set: {
            let c = Cafe.calendar.dateComponents([.hour, .minute], from: $0); minutes = c.hour! * 60 + c.minute!
        }, displayedComponents: .hourAndMinute)
            .environment(\.locale, Locale(identifier: "fr_BE")).environment(\.timeZone, Cafe.calendar.timeZone).environment(\.calendar, Cafe.calendar)
            .font(.body).foregroundStyle(T.cobalt).tint(T.cobalt).frame(minHeight: T.tap)
    }
}
struct SlotEditor: View {
    @Binding var slot: Slot
    var body: some View {
        VStack(spacing: 0) { HourPicker(label: "Ouvre à", minutes: $slot.opens); HourPicker(label: "Ferme à", minutes: $slot.closes) }
        if slot.closes < slot.opens { Text("Ferme le lendemain.").font(.footnote).foregroundStyle(T.muted) }
    }
}
/// Un jour : fermé, un ou deux créneaux. `slots` nil : pas encore rempli.
struct DayEditor: View {
    let day: Int
    @Binding var slots: [Slot]?
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            Text(Heure.jours[day].capitalized).font(.body.bold()).accessibilityAddTraits(.isHeader)
            Flow(spacing: T.s2) {
                FilterChip(label: "Ouvert", on: slots?.isEmpty == false) { if slots?.isEmpty != false { slots = [Slot()] } }
                FilterChip(label: "Fermé", on: slots?.isEmpty == true) { slots = [] }
            }
            if let now = slots {
                ForEach(Array(now.enumerated()), id: \.element.id) { i, slot in
                    SlotEditor(slot: Binding { slots?.first { $0.id == slot.id } ?? slot } set: { new in if let at = slots?.firstIndex(where: { $0.id == slot.id }) { slots![at] = new } })
                    if i > 0 { Button("Retirer ce créneau") { slots?.removeAll { $0.id == slot.id } }.buttonStyle(SmallAct()) }
                }
                if now.count == 1 { Button("Ajouter un second créneau") { slots?.append(Slot(opens: 14 * 60, closes: 18 * 60)) }.buttonStyle(SmallAct()) }
            }
        }
        .foregroundStyle(T.cobalt).modifier(FaultMark(label: Heure.jours[day].capitalized)).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
    }
}
/// Un jour du calendrier, à Bruxelles, en « AAAA-MM-JJ ».
struct DayPicker: View {
    let label: String
    @Binding var key: String
    var from: Date?
    var body: some View {
        DatePicker(label, selection: Binding { Heure.date(key) ?? Date() } set: { key = Heure.key($0) }, in: (from ?? .distantPast)..., displayedComponents: .date)
            .environment(\.locale, Locale(identifier: "fr_BE")).environment(\.timeZone, Cafe.calendar.timeZone).environment(\.calendar, Cafe.calendar)
            .font(.body.bold()).foregroundStyle(T.cobalt).tint(T.cobalt).frame(minHeight: T.tap)
    }
}

/// Une photo choisie, réduite et recodée en JPEG : plus légère, et sans sa position ni sa date.
enum Shot {
    static func jpeg(_ data: Data, max side: Int = 2400) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: side] as CFDictionary) else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.85)
    }
    static func load(_ item: PhotosPickerItem) async -> Data? {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
        return await Task.detached { jpeg(data) }.value
    }
}

/// Le cadre d'une feuille de saisie : son titre, un seul bouton qui envoie, toujours en bas, et la sortie. Rien ne se ferme pendant l'envoi, et ce
/// qu'on a changé ne se perd pas sans qu'on le dise.
struct FormSheet<Content: View>: View {
    let title: String
    let button: String
    var danger = false
    let busy: Bool
    /// Quelque chose est écrit ou changé.
    let dirty: Bool
    var fault: Fault?
    let send: () -> Void
    @ViewBuilder let content: Content
    @State private var leaving = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: T.s5) { content; FaultEnd() }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4).padding(.vertical, T.s5)
            }
            .scrollDismissesKeyboard(.interactively).modifier(FaultScroll(fault: fault))
            .actionFooter { if danger { act.buttonStyle(DangerStyle()) } else { act.buttonStyle(ActStyle(main: true)) } }.environment(\.shellTab, nil)
            .background(T.crema.ignoresSafeArea())
            .modifier(PageBar(title: title, compact: true))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { if dirty { leaving = true } else { dismiss() } }.disabled(busy) } }
            .confirmationDialog("Abandonner ce que tu as écrit\u{00A0}?", isPresented: $leaving, titleVisibility: .visible) {
                Button("Abandonner", role: .destructive) { dismiss() }
                Button("Continuer", role: .cancel) {}
            }
        }
        .tint(T.cobalt).interactiveDismissDisabled(busy || dirty).presentationDetents([.large])
    }
    private var act: some View { Button(action: send) { if busy { ProgressView().tint(T.cobalt).accessibilityLabel("Envoi") } else { Text(button) } }.disabled(busy) }
}

@MainActor func announce(_ text: String) { UIAccessibility.post(notification: .announcement, argument: text) }
