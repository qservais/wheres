import SwiftUI

/// « Mon mois » : les petites manies, telles que le site les compte et les dit.
struct MonthScreen: View {
    let active: Bool
    @ObservedObject var passport: PassportModel
    @State var month: String?
    @StateObject private var model = RecapModel<MonthRecap>()
    @Environment(\.dynamicTypeSize) private var size
    @EnvironmentObject private var router: AppRouter
    private struct Key: Equatable { let month: String?, round: Int, life: Int }

    var body: some View {
        PassportPage(title: "Mes petites manies", active: active) {
            MemberGate(heard: model.heard, waiting: "Chargement de ton mois", retry: passport.retry) { m in
                if m.off {
                    StateMessage(title: "Manies coupées", text: "Tu les as désactivées sur cet appareil.") { Button("Ouvrir les réglages") { router.go("/fr/profil/parametres/#manies") }.buttonStyle(ActStyle()) }
                } else {
                    HStack {
                        turn("chevron.left", "Mois précédent", m.previous)
                        SectionTitle(text: m.label).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                        turn("chevron.right", "Mois suivant", m.next)
                    }
                    if m.passages == 0 { Text("Aucun passage daté de ce mois dans ton passeport.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
                    if !m.figures.isEmpty {
                        Rangs(columns: size.isAccessibilitySize ? 1 : min(3, m.figures.count), gap: T.s2, rowGap: T.s4) { ForEach(Array(m.figures.enumerated()), id: \.offset) { _, f in Figure(value: f.value, unit: f.unit) } }
                            .padding(.vertical, T.s5).padding(.horizontal, T.s2).background(T.paperHi)
                    }
                    VStack(spacing: 0) { ForEach(m.lines) { l in Line(title: l.title, name: l.name, note: l.note) } }
                    if let text = m.shareText { Share(title: "Partager mon mois", text: text, without: " : ni café, ni quartier, ni horaire, ni ton nom") }
                }
            }
        }
        .task(id: Key(month: month, round: passport.round, life: passport.life)) { model.sync(router, "/api/me/month/" + (month.map { "?m=\($0)" } ?? ""), round: passport.round, life: passport.life, MonthRecap.init) }
    }
    private func turn(_ icon: String, _ label: String, _ to: String?) -> some View {
        Button { Haptic.choice(); month = to } label: { Image(systemName: icon).font(.body.bold()).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).background(Circle().fill(T.paperHi)).contentShape(Circle()) }
            .buttonStyle(PressStyle()).disabled(to == nil).opacity(to == nil ? 0.35 : 1).accessibilityLabel(label)
    }
}

/// « Mon année en cafés ».
struct YearScreen: View {
    let active: Bool
    @ObservedObject var passport: PassportModel
    @StateObject private var model = RecapModel<YearRecap>()
    @State private var open: Passport.Slot?
    @EnvironmentObject private var router: AppRouter
    private struct Key: Equatable { let round: Int, life: Int }

    var body: some View {
        PassportPage(title: "Mon année en cafés", active: active) {
            MemberGate(heard: model.heard, waiting: "Chargement de ton année", retry: passport.retry) { y in
                if y.pages.isEmpty { StateMessage(title: String(y.year), text: "\(String(y.year)) attend son premier café.", drawing: "Vide") { EmptyView() } } else {
                    SectionTitle(text: String(y.year))
                    VStack(spacing: 0) {
                        ForEach(y.pages) { p in
                            VStack(alignment: .leading, spacing: T.s1) {
                                Text(p.title).font(.subheadline.bold())
                                Text((p.value ?? p.name ?? "").poster).font(.poster).minimumScaleFactor(0.4).foregroundStyle(T.tomate)
                                Text(p.unit).font(.body.bold())
                                if let note = p.note { Text(note).font(.subheadline).foregroundStyle(T.muted) }
                            }
                            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, T.s4).overlay(alignment: .bottom) { Hairline() }.accessibilityElement(children: .combine)
                        }
                    }
                    if !y.quartiers.isEmpty { VStack(alignment: .leading, spacing: T.s3) { SectionTitle(text: "Tes quartiers"); Flow { ForEach(y.quartiers, id: \.self) { AttrChip(label: $0) } } } }
                    if !y.stickers.isEmpty {
                        VStack(alignment: .leading, spacing: T.s3) {
                            SectionTitle(text: "Tes stickers")
                            Rangs(columns: 3, gap: T.s2, rowGap: T.s5) { ForEach(y.stickers) { s in StickerCell(slot: .held(s), side: 92) { open = $0 } } }
                        }
                    }
                    if let text = y.shareText { Share(title: "Partager mon année", text: text) }
                }
            }
        }
        .sheet(item: $open) { StickerSheet(slot: $0).environmentObject(router) }
        .task(id: Key(round: passport.round, life: passport.life)) { model.sync(router, "/api/me/year/", round: passport.round, life: passport.life, YearRecap.init) }
    }
}

private struct Figure: View {
    let value: String, unit: String
    var body: some View {
        VStack(spacing: 2) { Text(value).font(.poster).foregroundStyle(T.tomate).minimumScaleFactor(0.5).lineLimit(1); Text(unit).font(.footnote.bold()).foregroundStyle(T.cobalt).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
            .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
}
private struct Line: View {
    let title: String, name: String, note: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(T.muted)
            Text(name).font(.body.bold())
            if let note { Text(note).font(.subheadline) }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, T.s3).overlay(alignment: .bottom) { Hairline() }.accessibilityElement(children: .combine)
    }
}
/// Le partage du système, avec le texte du site et rien d'autre.
private struct Share: View {
    let title: String, text: String
    var without = ""
    var body: some View {
        VStack(spacing: T.s2) {
            ShareLink(item: "\(text)\n\(Site.base.absoluteString)") { Label(title, systemImage: "square.and.arrow.up") }.buttonStyle(ActStyle())
            Text("Seul ce texte part, avec l’adresse du site\(without).").font(.footnote).foregroundStyle(T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}
