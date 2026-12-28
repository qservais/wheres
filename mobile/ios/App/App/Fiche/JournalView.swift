import SwiftUI

/// « Journal » : ce que ce café est pour le membre. Privé : rien n'est écrit sur l'appareil, tout s'efface à la déconnexion.
struct FicheJournal: View {
    let cafe: Cafe
    @ObservedObject var member: CafeMember
    @EnvironmentObject private var router: AppRouter
    @State private var loading = false

    var body: some View {
        if let journal = member.journal {
            if journal.passages.isEmpty { empty } else { full(journal) }
        } else if member.journalFailed {
            StateMessage(title: "Ton journal n’a pas pu être chargé", text: "Rien n’est perdu. Vérifie ta connexion, puis réessaie.") {
                Button("Réessayer") { Task { await member.retry() } }.buttonStyle(ActStyle())
            }
            .padding(.top, T.s3)
        } else { Waiting(label: "Chargement de ton journal").frame(height: 160) }
    }

    private var empty: some View {
        StateMessage(title: "Pas encore de passage", text: cafe.status == "closed" ? "Tu n’as rien noté ici avant sa fermeture." : "Ton premier tampon ici ouvrira cette page.") {
            if cafe.status != "closed" { Button("Tamponner") { router.stamp(cafe) }.buttonStyle(ActStyle()) }
        }
        .padding(.top, T.s3)
    }

    private func full(_ journal: Journal) -> some View {
        let now = Clock.now()
        return VStack(alignment: .leading, spacing: T.s5) {
            VStack(alignment: .leading, spacing: T.s1) {
                PosterText(text: journal.total == 1 ? "1 passage" : "\(journal.total) passages", font: .poster).accessibilityAddTraits(.isHeader)
                if let last = journal.last(now: now) { Text(last).font(.body.weight(.semibold)) }
                if !journal.drinks.isEmpty { Text(journal.drinks.map { $0.count == 1 ? $0.name : "\($0.name) × \($0.count)" }.joined(separator: ", ")).font(.body).accessibilityLabel("Boissons notées : " + journal.drinks.map { "\($0.name), \($0.count) fois" }.joined(separator: ", ")) }
            }
            .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(journal.passages) { p in passage(p, now: now) }
                if journal.next != nil {
                    Button { loading = true; Task { await member.readMore(); loading = false } } label: { if loading { ProgressView().tint(T.cobalt) } else { Text("Voir la suite") } }
                        .buttonStyle(ActStyle()).disabled(loading).padding(.top, T.s4)
                }
            }
            Button { router.visit(Site.base.appendingPathComponent("fr/passport/journal/").appending(queryItems: [URLQueryItem(name: "cafe", value: cafe.id)])) } label: {
                NavRow(title: "Ouvrir dans mon journal", icon: "book.closed", detail: "Corriger une date, une boisson, une note")
            }
            .buttonStyle(PressStyle())
        }
    }

    private static let status: [Passage.Status: (label: String, icon: String)] = [.confirmed: ("Sur place", "checkmark.seal.fill"), .declared: ("Notée", "pencil"), .souvenir: ("Souvenir", "clock.arrow.circlepath")]

    private func passage(_ p: Passage, now: Date) -> some View {
        let state = Self.status[p.status]!, when = p.when(now: now)
        return VStack(alignment: .leading, spacing: T.s2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(when.prefix(1).uppercased() + when.dropFirst()).font(.body.bold())
                (Text(Image(systemName: state.icon)) + Text("  " + [state.label, p.drink].compactMap { $0 }.joined(separator: " · "))).font(.subheadline)
                    .accessibilityLabel([state.label, p.drink].compactMap { $0 }.joined(separator: ", "))
            }
            if let note = p.note { Text(note).font(.body).textSelection(.enabled) }
            if p.photo != nil { // sa place est prise d'avance : rien ne saute quand elle arrive
                Color.clear.aspectRatio(1.5, contentMode: .fit).background(T.paperLo)
                    .overlay { if let shot = member.shots[p.id] { Image(uiImage: shot).resizable().scaledToFill().transition(.opacity) } }
                    .clipped().animation(Motion.change, value: member.shots[p.id] != nil)
                    .accessibilityElement().accessibilityLabel("Ta photo, \(when)").accessibilityAddTraits(.isImage).accessibilityHidden(member.shotsFailed.contains(p.id))
                    .overlay {
                        if member.shotsFailed.contains(p.id) {
                            VStack(spacing: T.s2) {
                                Text("La photo n’a pas pu être chargée.").font(.footnote).multilineTextAlignment(.center)
                                Button("Réessayer") { Task { await member.readShot(p) } }.buttonStyle(ActStyle()).accessibilityLabel("Réessayer de charger la photo")
                            }
                            .padding(T.s3).dynamicTypeSize(...DynamicTypeSize.accessibility1) // dans la place de la photo
                        }
                    }
                    .task(id: member.round) { await member.readShot(p) }
            }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }
}
