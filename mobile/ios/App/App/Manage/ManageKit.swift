import ImageIO
import PhotosUI
import SwiftUI

// Les champs de l'espace gérant et de la Gestion, posés sur le kit de la maison.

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
        .foregroundStyle(T.cobalt)
        .onChange(of: text) { if $0.count > limit { text = String($0.prefix(limit)) } }
    }
}

struct LineField: View {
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
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
}

/// Une case à cocher avant un geste qui engage.
struct Pledge: View {
    let text: String
    @Binding var on: Bool
    var body: some View { Toggle(isOn: $on) { Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }.tint(T.cobalt).frame(minHeight: T.tap) }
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
        .foregroundStyle(T.cobalt).padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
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

/// Le cadre d'une feuille de saisie : son titre, ce qui manque, un seul bouton qui envoie, et la sortie. Rien ne se ferme pendant l'envoi.
struct FormSheet<Content: View>: View {
    let title: String
    let button: String
    var danger = false
    let busy: Bool
    var problem: String?
    let send: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: T.s5) {
                    content
                    if let problem { Problem(text: problem) }
                    if danger { act.buttonStyle(DangerStyle()) } else { act.buttonStyle(ActStyle(main: true)) }
                }
                .padding(.horizontal, T.s4).padding(.vertical, T.s5)
            }
            .scrollDismissesKeyboard(.interactively).background(T.crema.ignoresSafeArea())
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() }.disabled(busy) } }
        }
        .tint(T.cobalt).interactiveDismissDisabled(busy)
    }
    private var act: some View { Button(action: send) { if busy { ProgressView().tint(T.cobalt).accessibilityLabel("Envoi") } else { Text(button) } }.disabled(busy) }
}

@MainActor func announce(_ text: String) { UIAccessibility.post(notification: .announcement, argument: text) }
