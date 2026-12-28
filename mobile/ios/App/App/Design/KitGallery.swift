#if DEBUG
import SwiftUI

/// Le kit et ses états sur une page, en debug seulement : `-WCKit YES` au lancement, ou l'aperçu de Xcode.
struct KitGallery: View {
    @State private var on = true
    @State private var view = 0
    @State private var text = ""
    @State private var closed = false
    @FocusState private var focused: Bool
    private let states: [OpenStatus] = [
        OpenStatus(state: .open, lead: "Ouvert", rest: "jusqu’à 18 h"), OpenStatus(state: .soon, lead: "Ouvert", rest: "Ferme dans 12 min"),
        OpenStatus(state: .closed, lead: "Fermé", rest: "Rouvre demain à 8 h 30"), .unsure, .tempClosed, .closedForGood,
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                Text("Le kit".poster).font(.poster).foregroundStyle(T.cobalt)
                part("Couleurs") {
                    Flow { ForEach([("Crema", T.crema), ("Papier clair", T.paperHi), ("Papier foncé", T.paperLo), ("Cobalt", T.cobalt), ("Miel", T.miel), ("Tomate", T.tomate), ("Espresso", T.espresso), ("Discret", T.muted), ("Filet", T.hairline)], id: \.0) { name, color in
                        VStack(alignment: .leading, spacing: 2) { Rectangle().fill(color).frame(width: 78, height: 44).border(T.hairline); Text(name).font(.footnote) }
                    } }
                }
                part("Typographie") {
                    Text("AFFICHE").font(.poster); Text("TÊTE DE QUARTIER").font(.lead); Text("SECTION").font(.section); Text("TITRE COMPACT").font(.bar)
                    Text("Texte courant").font(.body); Text("Texte secondaire").font(.subheadline).foregroundStyle(T.muted)
                }
                part("Actions") {
                    Button("Action principale") { Haptic.action() }.buttonStyle(ActStyle(main: true))
                    Button("Action") { Haptic.action() }.buttonStyle(ActStyle())
                    Button("Inactive") {}.buttonStyle(ActStyle(main: true)).disabled(true)
                }
                part("Filtres et vues") {
                    Flow { FilterChip(label: "Matcha", on: on) { on.toggle() }; FilterChip(label: "Terrasse", on: !on) { on.toggle() }; FilterChip(label: "Filtres", on: false, icon: "IconSliders") {}; AttrChip(label: "Chiens admis") }
                    Seg(label: "Vues", items: [(0, "Infos"), (1, "Les prix"), (2, "Journal")], on: view) { view = $0 }
                }
                part("Recherche") { SearchField(prompt: "Café, rue, quartier…", text: $text, focused: $focused) }
                part("Lignes") {
                    VStack(spacing: 0) { NavRow(title: "Horaires", icon: "clock"); NavRow(title: "Mon journal", icon: "book.closed", detail: "Dernier passage le 15 octobre", value: "12") }
                }
                part("Ouverture") {
                    ForEach(states, id: \.lead) { OpenLine(status: $0) }
                    VStack(alignment: .leading) { ForEach(states.prefix(3), id: \.rest) { OpenLine(status: $0, onCobalt: true) } }.padding(T.s4).frame(maxWidth: .infinity, alignment: .leading).background(T.cobalt)
                }
                part("Surface de commande") {
                    ZStack {
                        LinearGradient(colors: [T.miel, T.tomate, T.cobalt], startPoint: .leading, endPoint: .trailing)
                        Button { closed.toggle() } label: { Text(closed ? "" : "Toucher").font(.body.bold()).foregroundStyle(T.cobalt).frame(width: closed ? 60 : 240, height: 60) }
                            .buttonStyle(.plain).commandSurface(Capsule(), tint: closed ? T.cobalt : nil).animation(Motion.morph, value: closed)
                    }
                    .frame(height: 120)
                }
                part("États") {
                    Notice(text: "Impossible pour le moment. Réessaie."); OfflineBanner(text: "Hors ligne : liste du 27 décembre à 14 h 05. Les horaires ont pu changer.")
                    StateMessage(title: "Aucun café ne correspond", text: "Essaie un autre mot ou retire un filtre.", drawing: "Vide") { Button("Tout effacer") {}.buttonStyle(ActStyle()) }
                    StateMessage(title: "Pas de réseau", text: "Vérifie ta connexion, puis réessaie.", drawing: "Pluie") { Button("Réessayer") {}.buttonStyle(ActStyle()) }
                    Waiting(label: "Chargement").frame(height: 80)
                    FeedPlaceholder()
                }
            }
            .padding(T.s4)
        }
        .foregroundStyle(T.cobalt)
        .background(T.crema.ignoresSafeArea())
    }
    private func part<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View { VStack(alignment: .leading, spacing: T.s3) { Hairline(); SectionTitle(text: title); content() } }
}

#Preview { KitGallery() }
#endif
