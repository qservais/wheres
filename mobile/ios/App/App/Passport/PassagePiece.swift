import SwiftUI

// Une seule grammaire pour un passage : son cachet, confirmé ou noté, sa date, sa boisson, sa note, sa photo.

/// Un passage. `cafe` : son nom, hors de sa fiche. `photo` : l'image privée, que chaque écran lit à sa façon. `edit` : le corriger.
/// VoiceOver l'entend d'une traite ; ouvrir le café et corriger sont ses actions.
struct PassageRow<Photo: View>: View {
    let passage: Passage
    var cafe: String?
    var open: (() -> Void)?
    var edit: (() -> Void)?
    @ViewBuilder let photo: Photo
    @Environment(\.dynamicTypeSize) private var size

    private var when: String { Jour.full(passage.day) }
    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(alignment: .top, spacing: T.s2) {
                if let open { Button(action: open) { head }.buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityHint("Ouvre le café") } else { head.accessibilityElement(children: .combine) }
                if let edit {
                    Button(action: edit) { Image(systemName: "pencil").font(.body.bold()).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                        .buttonStyle(PressStyle()).accessibilityLabel("Corriger le passage\(cafe.map { " chez \($0)" } ?? ""), \(when)")
                }
            }
            if let note = passage.note { PassageNote(text: note) }
            photo
        }
        .padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
    }
    private var head: some View {
        // Très grand texte : le cachet reste, au-dessus des mots.
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(alignment: .center, spacing: T.s3))
        return line {
            CachetView(id: passage.id, day: passage.day, side: 72, pale: passage.status != .confirmed)
            VStack(alignment: .leading, spacing: 2) {
                if let cafe { Text(cafe).font(.body.bold()) }
                Text(when).font(cafe == nil ? .body.bold() : .subheadline)
                passage.line.font(.subheadline).foregroundStyle(T.muted)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(T.cobalt)
    }
}

/// La trace du jour, sur la fiche du café qu'on vient de tamponner : le cachet en petit, et ce que le site a dit. Elle mène au journal du café.
struct TodayTrace: View {
    let trace: Stamp.Trace
    let open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: T.s3) {
                CachetView(id: trace.id, day: trace.day, side: 52, pale: !trace.confirmed)
                Text(trace.text).font(.subheadline.bold()).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.footnote.bold()).accessibilityHidden(true)
            }
            .foregroundStyle(T.cobalt).frame(minHeight: T.rowH).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityHint("Ouvre ton journal de ce café")
    }
}
