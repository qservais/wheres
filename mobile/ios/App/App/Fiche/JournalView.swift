import SwiftUI

/// « Journal » : ce que ce café est pour le membre, comme une page de passeport tamponnée. Privé : rien n'est écrit sur l'appareil, tout s'efface à la déconnexion.
/// Seule la visite du jour se garde jusqu'au soir (PassportModel) : sans réseau, on la revoit ici.
struct FicheJournal: View {
    let cafe: Cafe
    @ObservedObject var member: CafeMember
    @ObservedObject var passport: PassportModel
    @EnvironmentObject private var router: AppRouter
    @State private var loading = false

    var body: some View {
        if let journal = member.journal, !journal.passages.isEmpty {
            full(journal)
        } else if let today = passport.trace(cafe.id, now: Clock.now()) { // un journal vide lu avant ce tampon ne le contredit pas
            kept(today)
        } else if member.journal != nil {
            empty
        } else if member.journalFailed {
            SceneState(tone: .praline, title: "Ton journal n’a pas pu être chargé", text: "Rien n’est perdu. \(Trouble.now.text)", pose: Trouble.now.pose, top: T.s5) {
                Button("Réessayer") { Task { await member.retry() } }.buttonStyle(ActStyle())
            }
        } else { TabWait(label: "Chargement de ton journal", ground: T.praline) }
    }

    /// Le journal n'est pas là : la visite du jour, que le téléphone connaît, puis ce qui manque.
    private func kept(_ trace: Stamp.Trace) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SideBySide(alignment: .center, gap: T.s4, stacked: T.s3) {
                CachetView(id: trace.id, day: trace.day, side: 128, pale: !trace.confirmed)
                PosterText(text: trace.text, font: .fiche(20, .title3)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(trace.text)
            .padding(.horizontal, T.s4).padding(.vertical, T.s5)
            if member.journalFailed {
                VStack(alignment: .leading, spacing: T.s3) {
                    Text("\(Trouble.now.title). Le reste de ton journal n’a pas pu être chargé.").font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    Button("Réessayer") { Task { await member.retry() } }.buttonStyle(ActStyle())
                }
                .padding(.horizontal, T.s4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var empty: some View {
        // Un ami est passé : sa ligne ouvre la phrase, sans rien à toucher.
        let text = [member.friendsHere, cafe.status == "closed" ? "Tu n’as rien noté ici avant sa fermeture." : "Ton premier tampon ici ouvrira cette page."].compactMap { $0 }.joined(separator: " ")
        return SceneState(tone: .praline, title: "Pas encore de passage", text: text, pose: .empty, top: T.s5) {
            if cafe.status != "closed" { Button("Tamponner") { router.stamp(cafe) }.buttonStyle(ActStyle()) }
        }
    }

    private func full(_ journal: Journal) -> some View {
        let now = Clock.now()
        return VStack(alignment: .leading, spacing: 0) {
            head(journal, now).zIndex(0)
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(journal.passages.enumerated()), id: \.element.id) { i, p in
                    FicheJournalEntry(passage: p, first: i == 0, now: now, image: member.shots[p.id], failed: member.shotsFailed.contains(p.id)) { Task { await member.readShot(p) } }
                        .task(id: member.round) { if p.photo != nil { await member.readShot(p) } }
                }
                if journal.next != nil {
                    Button { loading = true; Task { await member.readMore(); loading = false } } label: { if loading { GrainTurn().accessibilityElement().accessibilityLabel("Un instant") } else { Text("Voir la suite") } }
                        .buttonStyle(ActStyle()).disabled(loading).padding(.top, T.s4).padding(.horizontal, T.s4)
                }
            }
            .zIndex(1) // le premier cachet mord sur l'aplat
            Button { router.visit(Site.base.appendingPathComponent("fr/passport/journal/").appending(queryItems: [URLQueryItem(name: "cafe", value: cafe.id)])) } label: {
                NavRow(title: "Ouvrir dans mon journal", kit: .edit, detail: "Corriger une date, une boisson, une note")
            }
            .buttonStyle(PressStyle()).padding(.horizontal, T.s4).padding(.top, T.s4)
        }
    }

    private func head(_ journal: Journal, _ now: Date) -> some View {
        VStack(alignment: .leading, spacing: T.s1) {
            PosterFit(journal.total == 1 ? "1 passage" : "\(journal.total) passages", tone: .praline, budget: 70, lines: 1...1, slams: false)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, T.s2)
            // Un ou deux passages : les lignes dessous disent déjà la date et la boisson.
            if journal.total > 2, let last = journal.last(now: now) { Text(last) }
            if journal.total > 2, !journal.drinks.isEmpty {
                Text(journal.drinks.map { $0.count == 1 ? $0.name : "\($0.name) × \($0.count)" }.joined(separator: ", "))
                    .accessibilityLabel("Boissons notées\u{00A0}: " + journal.drinks.map { "\($0.name), \($0.count) fois" }.joined(separator: ", "))
            }
            // « lea et 2 amis ont un tampon ici. » : la phrase du site, sans date ni lien. Rien si aucun ami n'y a de tampon.
            if let friends = member.friendsHere { Text(friends) }
        }
        .font(.body.weight(.semibold)).foregroundStyle(T.espresso).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, T.s4).padding(.top, T.s5).padding(.bottom, T.s6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { T.praline.torn(.bottom, seed: TornEdge.seed(cafe.id + "journal")) }
    }
}

/// Un passage dans la page du café : son cachet à gauche, ce qu'on y a bu en titre, la note au feutre si elle est courte, la photo en tirage.
struct FicheJournalEntry: View {
    let passage: Passage
    /// Le plus récent : son cachet est plus grand et mord sur l'aplat.
    let first: Bool
    let now: Date
    let image: UIImage?, failed: Bool
    let retry: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        SideBySide(alignment: .top, gap: T.s4, stacked: T.s3) {
            CachetView(id: passage.id, day: passage.day, side: first ? 128 : 96, pale: passage.status != .confirmed)
                .padding(.top, first && !size.isAccessibilitySize ? -24 : 0) // il mord franchement : à 14, il ne faisait que frôler la déchirure
                .frame(width: size.isAccessibilitySize ? nil : 128) // une seule colonne de cachets : les boissons s’alignent d’un passage à l’autre
            VStack(alignment: .leading, spacing: T.s2) {
                words
                if let note = passage.note { HandNote(text: note) }
                if passage.photo != nil { PassageShot(image: image, failed: failed, label: "Ta photo, \(passage.when(now: now))", retry: retry).padding(.vertical, T.s1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, first ? T.s3 : 0)
        }
        .padding(.horizontal, T.s4).padding(.top, first ? 0 : T.s4).padding(.bottom, T.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline().padding(.horizontal, T.s4) }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            PosterText(text: passage.drink ?? passage.status.label, font: .fiche(20, .title3))
            if passage.drink != nil { Text(passage.status.label).font(.subheadline).foregroundStyle(T.muted) }
            Text(passage.when(now: now)).font(.subheadline).foregroundStyle(T.muted)
        }
        .foregroundStyle(T.cobalt).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// Une note courte, d'une seule ligne, s'écrit au feutre ; plus longue, elle se lit en texte courant.
private struct HandNote: View {
    let text: String
    private var short: Bool { text.count <= 60 && !text.contains("\n") }
    var body: some View {
        if short {
            Text(text).font(Annotation.font(18, relativeTo: .body)).foregroundStyle(T.tomateText).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        } else { PassageNote(text: text) }
    }
}

// MARK: Un passage, sur la fiche et dans le journal du Passeport

extension Passage.Status {
    /// Les mêmes mots partout : confirmée (sur place, par la position), notée (sans confirmation), souvenir (ajouté après coup).
    var label: String { switch self { case .confirmed: "Visite confirmée"; case .declared: "Visite notée"; case .souvenir: "Souvenir" } }
}
extension Passage {
    /// « Visite confirmée · Flat white »
    var line: Text {
        let said = [status.label, drink].compactMap { $0 }
        return Text(said.joined(separator: "\u{00A0}· ")).accessibilityLabel(said.joined(separator: ", "))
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
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        PrintedPhoto(image: image, ratio: nil).taped(size.isAccessibilitySize ? 0 : -2.5)
            .background { Rectangle().fill(T.cobalt).padding(-T.stroke).rotationEffect(.degrees(size.isAccessibilitySize ? 0 : -2.5)) } // papier clair sur page claire : un filet le détache
            .frame(width: 168, height: 126)
            .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(.isImage).accessibilityHidden(failed)
            .overlay {
                if failed {
                    VStack(spacing: T.s2) {
                        Text("Photo pas chargée").font(.footnote).foregroundStyle(T.cobalt).multilineTextAlignment(.center)
                        Button("Réessayer", action: retry).buttonStyle(SmallAct()).accessibilityLabel("Réessayer de charger la photo")
                    }
                    .padding(T.s2).dynamicTypeSize(...DynamicTypeSize.accessibility1) // dans la place de la photo
                }
            }
            .padding(.vertical, T.s1).frame(maxWidth: .infinity, alignment: .leading) // un tirage : le passage se lit d'abord
    }
}
