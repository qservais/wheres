import ImageIO
import PhotosUI
import SwiftUI

// Les champs de l'espace gérant et de la Gestion, posés sur les papiers des formulaires (Write/WriteKit.swift). Ce sont des outils : une tête courte,
// des onglets d'encre, des lignes serrées ; ni mascotte ni scotch dans une liste.

// MARK: La page

/// Un écran poussé de ces espaces : sa tête va jusqu'aux bords et sous l'heure, la suite est dans les marges. Relu tant qu'il est affiché, comme `PageScroll`.
struct DeskPage<Head: View, Content: View>: View {
    /// Le nom sur la plaque, quand la tête a défilé.
    let title: String
    let active: Bool
    /// Une autre adresse à lire (un filtre) : la lecture repart.
    var key = ""
    let read: () async -> Void
    /// Un aplat Praline, qui garde 64 libres pour les commandes.
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head.topTitle().zIndex(1)
                VStack(alignment: .leading, spacing: T.s5) { content }.padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s5)
            }
            .frame(maxWidth: .infinity, alignment: .leading).background(GrainProbe())
        }
        .modifier(GrainScroll(active: active))
        .scrollDismissesKeyboard(.interactively)
        .refreshable { router.reread(); await read() }
        .task(id: [active, router.signedIn, router.rereads, key] as [AnyHashable]) { if active { await read() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in if active { router.reread() } }
        .background(T.crema.ignoresSafeArea())
        .screenTop(title: title, tone: .praline)
    }
}

/// Une partie : son intertitre à l'encre (comme Réglages, `InkHead`), une note, ses lignes.
struct DeskGroup<Content: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            InkHead(title).padding(.bottom, T.s2)
            if let note { Text(note).font(.subheadline).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, T.s2) }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Un fait qui ne mène nulle part : son nom en petit, ce qu'il dit.
struct DeskFact: View {
    let label: String, text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) { Text(label).font(.footnote).foregroundStyle(T.muted); Text(text).font(.body) }
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).padding(.vertical, T.s2).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { Hairline() }.accessibilityElement(children: .combine)
    }
}

// MARK: Les champs

/// Un texte de plusieurs lignes, et ce qu'il reste quand la fin approche.
struct TextArea: View {
    let label: String
    var hint = ""
    @Binding var text: String
    let limit: Int
    @FocusState private var focused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            PaperBox(label: label, focused: focused) {
                TextField("", text: $text, prompt: Text(hint).foregroundColor(T.muted), axis: .vertical).lineLimit(3...8).font(.body).focused($focused)
            }
            .contentShape(Rectangle()).onTapGesture { focused = true }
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
        PaperBox(label: label, focused: focused) {
            TextField("", text: $text, prompt: Text(hint).foregroundColor(T.muted)).font(.body).keyboardType(keyboard).textContentType(content).focused($focused)
                .textInputAutocapitalization(keyboard == .default ? .sentences : .never).autocorrectionDisabled(keyboard != .default)
        }
        .contentShape(Rectangle()).onTapGesture { focused = true }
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
struct FormSheet<Content: View, Filled: Equatable>: View {
    let title: String
    /// Le café ou la proposition dont il s'agit.
    var detail: String?
    let button: String
    var danger = false
    let busy: Bool
    /// Quelque chose est écrit ou changé.
    let dirty: Bool
    @Binding var fault: Fault?
    let filled: Filled
    let send: () -> Void
    @ViewBuilder let content: Content
    @State private var leaving = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        FormPage(title: title, step: title, leave: "Annuler", locked: busy, close: { if dirty { leaving = true } else { dismiss() } }) {
            ShortHead(title: title, detail: detail)
        } content: { content; FaultEnd() }
            .modifier(FaultScroll(fault: $fault, filled: filled))
            .actionFooter { Button(button, action: send).buttonStyle(ActStyle(main: !danger, busy: busy, danger: danger)).disabled(busy).accessibilityLabel(busy ? "Envoi" : button) }
            .environment(\.shellTab, nil)
            .confirmationDialog("Abandonner ce que tu as écrit\u{00A0}?", isPresented: $leaving, titleVisibility: .visible) {
                Button("Abandonner", role: .destructive) { dismiss() }
                Button("Continuer", role: .cancel) {}
            }
            .interactiveDismissDisabled(busy || dirty)
            .covering(keeps: busy || dirty) // ici, pour tous les formulaires : une feuille du routeur attend celui qui est commencé
    }
}

@MainActor func announce(_ text: String) { UIAccessibility.post(notification: .announcement, argument: text) }
