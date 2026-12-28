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

    private func passage(_ p: Passage, now: Date) -> some View {
        let when = p.when(now: now)
        return VStack(alignment: .leading, spacing: T.s2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(when.prefix(1).uppercased() + when.dropFirst()).font(.headline)
                p.line.font(.subheadline).foregroundStyle(T.muted)
            }
            if let note = p.note { PassageNote(text: note) }
            if p.photo != nil {
                PassageShot(image: member.shots[p.id], failed: member.shotsFailed.contains(p.id), label: "Ta photo, \(when)") { Task { await member.readShot(p) } }
                    .task(id: member.round) { await member.readShot(p) }
            }
        }
        .foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
    }
}

// MARK: Un passage, sur la fiche et dans le journal du Passeport

extension Passage.Status {
    /// Les mêmes mots partout : confirmée (sur place, par la position), notée (sans confirmation), souvenir (ajouté après coup).
    var label: String { switch self { case .confirmed: "Visite confirmée"; case .declared: "Visite notée"; case .souvenir: "Souvenir" } }
    var icon: String { switch self { case .confirmed: "checkmark.seal.fill"; case .declared: "book.closed"; case .souvenir: "clock.arrow.circlepath" } }
}
extension Passage {
    /// « Visite confirmée · Flat white »
    var line: Text {
        let said = [status.label, drink].compactMap { $0 }
        return (Text(Image(systemName: status.icon)) + Text("  " + said.joined(separator: " · "))).accessibilityLabel(said.joined(separator: ", "))
    }
}
struct PassageNote: View {
    let text: String
    var body: some View { Text(text).font(.body).foregroundStyle(T.cobalt).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
}
/// La photo privée d'un passage. Sa place est prise d'avance : rien ne saute quand elle arrive.
struct PassageShot: View {
    let image: UIImage?, failed: Bool, label: String
    let retry: () -> Void
    var body: some View {
        Color.clear.aspectRatio(1.25, contentMode: .fit).background(T.paperLo)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill().transition(.opacity) } }
            .clipped().animation(Motion.change, value: image != nil)
            .accessibilityElement().accessibilityLabel(label).accessibilityAddTraits(.isImage).accessibilityHidden(failed)
            .overlay {
                if failed {
                    VStack(spacing: T.s2) {
                        Text("Photo pas chargée").font(.footnote).foregroundStyle(T.cobalt).multilineTextAlignment(.center)
                        Button("Réessayer", action: retry).buttonStyle(SmallAct()).accessibilityLabel("Réessayer de charger la photo")
                    }
                    .padding(T.s2).dynamicTypeSize(...DynamicTypeSize.accessibility1) // dans la place de la photo
                }
            }
            .frame(maxWidth: 200).frame(maxWidth: .infinity, alignment: .leading) // une vignette : le passage se lit d'abord
    }
}
