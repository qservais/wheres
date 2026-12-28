import SwiftUI

/// « Mon journal » : les passages, mois par mois, ou les cafés. Un passage ouvre son café ; le corriger ouvre la page du site.
struct JournalScreen: View {
    let active: Bool
    @ObservedObject var passport: PassportModel
    @StateObject private var model: JournalModel
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    init(filter: JournalFilter, active: Bool, passport: PassportModel) {
        self.active = active; self.passport = passport
        _model = StateObject(wrappedValue: JournalModel(filter: filter))
    }
    private struct Key: Equatable { let path: String, round: Int, life: Int }

    var body: some View {
        PassportPage(title: "Mon journal", active: active) {
            if model.heard.shown == .guest { GuestPassport() } else {
                Seg(label: "Vue du journal", items: [(false, "Passages"), (true, "Mes cafés")], on: model.filter.cafes) { cafes in
                    model.filter.cafes = cafes
                    if cafes { model.filter.cafe = nil }
                }
                if model.filter.cafes { album } else { filters; passages }
            }
        }
        .task(id: Key(path: model.filter.api(), round: passport.round, life: passport.life)) { model.sync(router, round: passport.round, life: passport.life) }
    }

    private func retry() { passport.retry() }

    // MARK: Filtres

    @ViewBuilder private var filters: some View {
        if let c = model.choices {
            Flow {
                if c.cities.count > 1 { pick("Ville", c.cities.map { ($0.id, $0.name) }, $model.filter.city) }
                pick("Statut", Self.statuses, $model.filter.status)
                if !c.years.isEmpty { pick("Année", c.years.map { ($0, $0) }, $model.filter.year) }
                if c.cafes.count > 1 { pick("Café", c.cafes.map { ($0.id, $0.place.shortName) }, $model.filter.cafe) }
            }
        }
        if model.filter.cafe != nil, model.choices == nil, let name = model.heard.value?.visits.first?.place.shortName { FilterChip(label: name, on: true) { model.filter.cafe = nil } }
    }
    private static let statuses = [Passage.Status.confirmed, .declared, .souvenir].map { ($0.rawValue, $0.label) }

    /// Une pastille qui déroule ses choix. Rien de choisi : elle porte le nom du filtre.
    private func pick(_ name: String, _ items: [(id: String, label: String)], _ value: Binding<String?>) -> some View {
        let on = items.first { $0.id == value.wrappedValue }?.label ?? value.wrappedValue
        return Menu {
            if on != nil { Button("Tout effacer") { value.wrappedValue = nil } }
            ForEach(items, id: \.id) { item in Button { Haptic.choice(); value.wrappedValue = item.id } label: { if item.id == value.wrappedValue { Label(item.label, systemImage: "checkmark") } else { Text(item.label) } } }
        } label: {
            HStack(spacing: 6) { Text(on ?? name).lineLimit(1); Image(systemName: "chevron.down").font(.footnote.bold()).accessibilityHidden(true) }
                .font(.subheadline.weight(.semibold)).foregroundStyle(on == nil ? T.cobalt : T.crema)
                .padding(.horizontal, T.s4).frame(minHeight: T.tap)
                .background(Capsule().fill(on == nil ? T.paperHi : T.cobalt)).overlay(Capsule().strokeBorder(on == nil ? T.hairline : T.cobalt, lineWidth: T.stroke)).contentShape(Capsule())
        }
        .accessibilityLabel(name).accessibilityValue(on ?? "Tout")
    }

    // MARK: Passages

    private var passages: some View {
        MemberGate(heard: model.heard, waiting: "Chargement de ton journal", retry: retry) { log in
            if log.visits.isEmpty {
                if model.filter.isEmpty {
                    StateMessage(title: "Rien d’écrit pour l’instant", text: "Ton passeport attend son premier tampon.", drawing: "Vide") { Button("Trouver un café") { router.choose(.home) }.buttonStyle(ActStyle()) }
                } else {
                    StateMessage(title: "Aucun passage", text: "Rien ne correspond à ces filtres.") { Button("Tout effacer") { model.filter = JournalFilter() }.buttonStyle(ActStyle()) }
                }
            } else {
                Text(plural(log.total, "passage", "passages")).font(.subheadline.weight(.semibold)).foregroundStyle(T.muted)
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(log.months) { month in
                        SectionTitle(text: month.title).padding(.top, T.s4).padding(.bottom, T.s2)
                        ForEach(month.visits) { v in VisitRow(visit: v, passport: passport) { edit(v, log) } }
                    }
                }
                if log.next != nil {
                    Button { model.more(router) } label: { if model.busy { ProgressView().tint(T.cobalt) } else { Text("Voir la suite") } }.buttonStyle(ActStyle()).disabled(model.busy)
                }
            }
        }
    }
    private func edit(_ v: Passport.Visit, _ log: Log) { router.go(model.filter.edit(v.id, rank: log.visits.firstIndex { $0.id == v.id } ?? 0)) }

    // MARK: Mes cafés

    private var album: some View {
        MemberGate(heard: model.heard, waiting: "Chargement de tes cafés", retry: retry) { _ in
            if let c = model.choices {
                if c.cafes.isEmpty { StateMessage(title: "Aucun café pour l’instant", text: "Ton passeport attend son premier tampon.", drawing: "Vide") { EmptyView() } } else {
                    FilterChip(label: "Les plus visités d’abord", on: model.filter.often) { model.filter.often.toggle() }
                    LazyVStack(alignment: .leading, spacing: 0) { ForEach(c.album(often: model.filter.often)) { a in card(a) } }
                }
            } else { Waiting(label: "Chargement de tes cafés").frame(height: 160) }
        }
    }
    private func card(_ a: Log.Album) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { router.go(a.place.path) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.place.shortName).font(.body.bold())
                    if let line = a.closed ? "Fermé définitivement" : a.quartier { Text(line).font(.subheadline) }
                    if let day = a.lastDay { Text("Dernier passage : \(Jour.full(day))").font(.subheadline).foregroundStyle(T.muted) }
                }
                .foregroundStyle(T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(PressStyle())
            Button { model.filter = JournalFilter(cafe: a.id) } label: { Text(a.passages > 1 ? "Voir les \(a.passages) passages" : "Voir le passage").font(.subheadline.bold()).underline().foregroundStyle(T.cobalt).frame(minHeight: T.tap).contentShape(Rectangle()) }
                .buttonStyle(PressStyle()).accessibilityLabel((a.passages > 1 ? "Voir les \(a.passages) passages" : "Voir le passage") + " chez \(a.place.shortName)")
        }
        .padding(.top, T.s3).padding(.bottom, T.s1).overlay(alignment: .bottom) { Hairline() }
    }
}

/// Un passage : son cachet, son café, sa date, puis ce que le membre en a gardé.
private struct VisitRow: View {
    let visit: Passport.Visit
    @ObservedObject var passport: PassportModel
    let edit: () -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(alignment: .top, spacing: T.s2) {
                Button { router.go(visit.place.path) } label: {
                    HStack(alignment: .center, spacing: T.s3) {
                        if !size.isAccessibilitySize { CachetView(id: visit.id, day: visit.day, side: 72) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(visit.place.shortName).font(.body.bold())
                            Text(Jour.full(visit.day)).font(.subheadline)
                            visit.passage.line.font(.subheadline).foregroundStyle(T.muted)
                        }
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(T.cobalt)
                }
                .buttonStyle(PressStyle()).accessibilityElement(children: .combine).accessibilityHint("Ouvre le café")
                Button(action: edit) { Image(systemName: "pencil").font(.body.bold()).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
                    .buttonStyle(PressStyle()).accessibilityLabel("Corriger le passage chez \(visit.place.shortName), \(Jour.full(visit.day))")
            }
            if let note = visit.note { PassageNote(text: note) }
            if let photo = visit.photo { PrivatePhoto(path: photo, label: "Ta photo, \(visit.place.shortName), \(Jour.full(visit.day))", passport: passport) }
        }
        .padding(.vertical, T.s3).overlay(alignment: .bottom) { Hairline() }
    }
}

/// La photo d'un passage : elle demande la session et ne reste qu'en mémoire. Sa place est prise d'avance.
private struct PrivatePhoto: View {
    let path: String, label: String
    @ObservedObject var passport: PassportModel
    @State private var image: UIImage?
    @State private var failed = false
    var body: some View {
        PassageShot(image: image, failed: failed, label: label) { failed = false; Task { await load() } }
            .task(id: passport.life) { image = nil; await load() }
    }
    private func load() async {
        let got = await passport.image(path)
        guard !Task.isCancelled else { return }
        withAnimation(Motion.change) { image = got }
        failed = got == nil
    }
}
