import SwiftUI

// L'Accueil : la une du moment, puis le passeport, une sélection, les quartiers et tout le guide. Le site dit la situation (AccueilModel) ; sans lui, ou
// avant ces routes, la une se tire de la liste des cafés.

enum HomeEdition { static func cafes(_ n: Int) -> String { n == 1 ? "1 café" : "\(n) cafés" } }

/// Où mène l'Accueil.
@MainActor enum HomeDoor {
    static func catalogue() { Perf.mark("tap catalogue"); AppRouter.shared.nav.push(.catalogue) }
    static func list(_ list: ListFilter) { AppRouter.shared.nav.push(.list(list)) }
    static func cafe(_ route: CafeRoute) { AppRouter.shared.nav.push(.cafe(route)) }
    /// La recherche : le catalogue, clavier prêt. Il lit l'ancre à son arrivée ; posée après l'écran, elle ne passe pas par l'Accueil.
    static func search() {
        AppRouter.shared.nav.push(.catalogue)
        AppRouter.shared.anchor = "recherche"
    }
}

/// La panne se dit au-dessus de la page. Un seul rideau : la page descend et remonte collée au bas du bandeau, elle ne passe jamais sur ses mots.
private struct Bandeau: View {
    let text: String?
    /// Ce qu'il disait : il part avec ses mots.
    @State private var last = ""
    @State private var tall: CGFloat = 0
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        // Très grand texte : le motif seul. En trois lignes, il poussait « Voir le café » sous la barre.
        OfflineBanner(text: type.isAccessibilitySize ? last.prefix { $0 != ":" && $0 != "." }.trimmingCharacters(in: .whitespaces) : last).accessibilityLabel(last).padding(.vertical, T.s2).fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { tall = $0 } })
            .frame(height: open ? tall : 0, alignment: .bottom).clipped().accessibilityHidden(!open)
            .onAppear { last = text ?? ""; open = text != nil }
            .task(id: text) {
                if open, text != nil, text != last { // le réseau revient : entre deux états, un autre motif passe un instant avant la relecture
                    do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return }
                }
                if let text { last = text }
                withAnimation(still ? nil : Motion.change) { open = text != nil } // toute la page suit le même mouvement
            }
    }
}

/// La dernière une affichée. Pas un état : elle se lit dans le même rendu, sinon la photo de l'intro et celle de la page diffèrent.
@MainActor private final class Montree {
    private var une: Une?
    func une(_ now: Une, held: Bool) -> Une { if held, let une { return une }; une = now; return now }
}

struct HomePage: View {
    @ObservedObject var store: ExploreStore
    @ObservedObject var model: AccueilModel
    let member: Bool
    let active: Bool
    let up: () -> Void
    @Environment(\.accessibilityReduceMotion) private var still
    /// L'intro est partie : le trait de feutre peut se tracer.
    @State private var lit = !LaunchIntro.shared.isUp
    @State private var head: CGFloat = 0
    /// L'en-tête sans le bandeau « Hors ligne ».
    @State private var calm: CGFloat = 0
    @ObservedObject private var intro = IntroMarks.shared
    /// La une que l'intro découvre : une réponse arrivée entre-temps attend que le grain soit posé.
    @State private var last = Montree()
    /// Lu seul : observer toute la barre recalculerait la page à chaque repli.
    @State private var online = true

    /// Les ancres des sections, pour le pilote.
    enum Part: String, CaseIterable { case passeport, selection, quartiers, fin }

    var body: some View {
        TimelineView(.everyMinute) { tick in // un écran resté ouvert : « Ouvert » devient « Fermé » à l'heure
            let now = Clock.now(max(tick.date, Date())), newest = Une.pick(model, store, now: now), front = last.une(newest, held: intro.opening), selection = selection(now, front), first = selection?.0.featured == true && !coupon
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Bandeau(text: note).background(front.tone.ground).zIndex(1)
                    Rideau(tone: front.tone, wait: 0.26) { UneHeader(model: model, tone: $0).background($0.ground) }
                        .background(GeometryReader { g in Color.clear.onAppear { calm = g.size.height }.onChange(of: g.size.height) { calm = $0 } })
                }
                .background { front.tone.ground.padding(.top, -900) }.id(HomeView.topID).zIndex(1)
                .background(GeometryReader { g in Color.clear.onAppear { head = g.size.height }.onChange(of: g.size.height) { tall in withAnimation(still ? nil : Motion.change) { head = tall } } })
                UneView(model: model, store: store, front: front, now: now, lit: lit, active: active, from: head, calm: calm, tail: tail(front, first: first, selection: selection != nil), up: up)
                    .background(alignment: .top) { front.tone.ground.frame(height: T.s6).offset(y: -T.s5) } // sous l'en-tête : pas de jour entre les deux quand le bandeau les pousse
                    .enBloc()
                Group {
                    if first, let selection { SelectionBlock(selection: selection.0, cafes: selection.1, now: now).id(Part.selection).padding(.top, T.s6) }
                    if told(front) {} else if fresh(front) { if coupon { panel } } else { panel } // une visite vient d'être confirmée : ni objectif ni progression par-dessus
                    if !first, let selection { SelectionBlock(selection: selection.0, cafes: selection.1, now: now).id(Part.selection).padding(.top, T.s6) }
                    quartiers(now).id(Part.quartiers)
                    GuideEnd(model: model, store: store, up: up).padding(.top, T.s5).id(Part.fin)
                }
                .frame(maxWidth: 600, alignment: .leading).frame(maxWidth: .infinity)
            }
            .padding(.bottom, T.s5)
            .background(GrainProbe())
        }
        .onReceive(AppRouter.shared.dock.$online.removeDuplicates()) { online = $0; if !$0 { model.late() } }
        .task(id: model.due(after: Clock.now())) { await model.wait() } // un tampon de deux heures, un bon qui finit : à l'instant, pas à la minute suivante
        .task {
            while LaunchIntro.shared.isUp { do { try await Task.sleep(nanoseconds: 100_000_000) } catch { return } }
            lit = true
        }
        .task { // compté dès l'arrivée, sous l'intro aussi : son attente et celle-ci ne s'ajoutent pas
            do { try await Task.sleep(nanoseconds: AccueilModel.patience) } catch { return }
            model.late()
        }
    }

    /// Du bas de la une au premier mot de ce qui suit : l'écart du bloc, et sa marge.
    private func tail(_ front: Une, first: Bool, selection: Bool) -> CGFloat {
        !first && (fresh(front) ? coupon : !told(front)) ? T.s5 + T.s5 : selection ? T.s6 : T.s5 + T.s4
    }
    private var panel: some View { PassportPanel(model: model, store: store, member: member).padding(.top, T.s5).id(Part.passeport) }
    /// Le bon que la une porte déjà ne se rappelle pas une deuxième fois dessous.
    private func told(_ front: Une) -> Bool { if case .close(let cafe, let near) = front, near.bon, case .bon(_, _, let at, _) = model.mine(on: Clock.now())?.reminder { return at == cafe.name } else { return false } }
    private func fresh(_ front: Une) -> Bool { if case .carnet = front { return true } else { return false } }
    /// Hors ligne, ou le site se tait : de quand date ce qu'on lit.
    private var note: String? {
        if !online, !store.cafes.isEmpty { return "Hors ligne\u{00A0}: page gardée." }
        if let since = model.since, !store.refreshing { return "\(Trouble.now.title). Édition du \(ExploreView.stamp(since))." }
        return store.refreshing ? nil : store.staleSince.map(ExploreView.dated)
    }
    /// Un bon à utiliser passe avant une sélection mise en avant.
    private var coupon: Bool { if case .bon = model.mine(on: Clock.now())?.reminder { return true } else { return false } }
    /// Expirée, elle ne se montre plus : la relecture en apporte une autre. Il lui faut deux adresses de la liste.
    /// L'adresse « À deux pas » ne s'y répète pas : une autre du dossier prend sa place, comme sur le site.
    private func selection(_ now: Date, _ front: Une) -> (Accueil.Selection, [Cafe])? {
        let mine = model.mine(on: now)
        guard let s = mine != nil && model.sure ? mine?.selection : model.edition?.selection, s.holds(at: now) else { return nil }
        let by = { (id: String) in store.cafes.first { $0.id == id } }
        var cafes = s.cafes.compactMap(by)
        if front.nearby, let near = model.near(store, now: now)?.cafe, let k = cafes.prefix(2).firstIndex(where: { $0.id == near.id }),
           let other = (s.list ?? s.cafes).compactMap(by).first(where: { c in c.photo != nil && !cafes.prefix(2).contains { $0.id == c.id || $0.shortName == c.shortName } }) {
            cafes.removeAll { $0.id == other.id }; cafes.remove(at: k); cafes.insert(other, at: min(1, cafes.count))
        }
        return cafes.count < 2 ? nil : (s, cafes)
    }
    @ViewBuilder private func quartiers(_ now: Date) -> some View {
        let mine = model.mine(on: now), week = mine != nil && model.sure ? mine?.quartier : model.edition?.quartier
        VStack(alignment: .leading, spacing: 0) {
            Pointille()
            UneLink(title: "Explorer les quartiers", spread: true) { AppRouter.shared.nav.push(.club(.city(model.city))) }.padding(.vertical, T.s4)
            Pointille()
        }
        .padding(.horizontal, T.s4).padding(.top, T.s5)
        if let week, let cafe = store.cafes.first(where: { $0.id == week.cafe }) { QuartierBlock(quartier: week, cafe: cafe, now: now).padding(.top, T.s6) }
    }
}

extension View {
    /// La page descend sous le bandeau d'une seule pièce : sans cela, la photo arrivait avant son titre. Avant iOS 17, un léger décalage reste.
    @ViewBuilder func enBloc() -> some View { if #available(iOS 17, *) { geometryGroup() } else { self } }
}
