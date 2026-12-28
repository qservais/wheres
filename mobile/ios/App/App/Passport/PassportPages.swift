import SwiftUI
import UIKit

// Le passeport ouvert : ses derniers cachets sur une vraie page, une place libre pour le prochain, et les pages d'avant qu'on tourne du doigt.

struct PassportBook: View {
    let recent: [Passport.Visit]
    @ObservedObject var passport: PassportModel
    @StateObject private var journal = JournalModel(filter: JournalFilter())
    @State private var at = 0
    @State private var wide: CGFloat = 0
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    /// La page ouverte vient du Passeport ; les pages d'avant, du journal, lu tranche après tranche.
    private var pages: [[Passport.Visit]] {
        let all = Folio.pages(recent)
        guard let log = journal.heard.value, log.visits.prefix(recent.count).map(\.id) == recent.map(\.id) else { return all }
        return Folio.pages(log.visits)
    }
    private struct Key: Equatable { let round: Int, life: Int }

    var body: some View {
        let pages = pages, now = min(at, pages.count - 1)
        VStack(spacing: 0) {
            if size.isAccessibilitySize { leaf(Array(pages[0].suffix(2)), first: true) } else {
                leaf(pages[now], first: now == 0).hidden().accessibilityHidden(true) // elle donne sa taille au livre
                    .overlay { Leaves(count: pages.count, at: $at) { i in leaf(pages[min(i, pages.count - 1)], first: i == 0).environmentObject(router) } }
                    .background { if now < pages.count - 1 { T.paperHi.overlay(Rectangle().strokeBorder(T.hairline, lineWidth: 1)).offset(x: 3, y: 4) } } // les pages dessous
                    .accessibilityElement(children: .contain).accessibilityLabel("Page \(now + 1) sur \(pages.count)")
                if pages.count > 1 || recent.count == Folio.places - 1 { turn(pages, now) } // le journal arrive après : sa ligne est déjà là
            }
        }
        .background { GeometryReader { g in Color.clear.onAppear { wide = g.size.width }.onChange(of: g.size.width) { wide = $0 } } }
        .task(id: Key(round: passport.round, life: passport.life)) { if !recent.isEmpty { journal.sync(router, round: passport.round, life: passport.life) } }
        .onChange(of: passport.life) { _ in at = 0 }
        .onChange(of: at) { i in if i >= pages.count - 2, journal.heard.value?.next != nil { journal.more(router) } }
        #if DEBUG
        .onChange(of: router.anchor) { a in if a == "page:avant" { at = Folio.step(at, 1, of: pages.count); router.anchor = nil } else if a == "page:apres" { at = Folio.step(at, -1, of: pages.count); router.anchor = nil } }
        #endif
    }

    private func leaf(_ visits: [Passport.Visit], first: Bool) -> some View {
        Leaf(visits: visits, first: first, wide: wide) { router.go($0.place.path) } stamp: { router.stampHere() }
    }

    /// Les mêmes pages, sans glisser : au bouton, et pour VoiceOver.
    private func turn(_ pages: [[Passport.Visit]], _ now: Int) -> some View {
        HStack {
            arrow("chevron.left", "Page d’avant", on: now < pages.count - 1) { at = Folio.step(at, 1, of: pages.count) }
            Text(Folio.span(pages[now]) ?? "Sans date").font(.subheadline.weight(.semibold)).foregroundStyle(T.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            arrow("chevron.right", "Page d’après", on: now > 0) { at = Folio.step(at, -1, of: pages.count) }
        }
    }
    private func arrow(_ icon: String, _ label: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: icon).font(.subheadline.bold()).foregroundStyle(T.cobalt).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }
            .buttonStyle(PressStyle()).opacity(on ? 1 : 0).disabled(!on).accessibilityHidden(!on).accessibilityLabel(label)
    }
}

/// Une page : six places, chacune son cachet, posé un peu de travers et un peu à côté, toujours au même endroit, et le même espace au-dessus du nom.
struct Leaf: View {
    let visits: [Passport.Visit]
    /// La page ouverte : le prochain tampon y a sa place.
    let first: Bool
    let wide: CGFloat
    let open: (Passport.Visit) -> Void
    let stamp: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    /// Le site n'a pas encore répondu : la page, ses six places, aucun passage.
    var waiting = false
    private var virgin: Bool { visits.isEmpty && !waiting }
    /// Sur un petit écran, les cachets rapetissent : deux ne se recouvrent jamais. Seul sur une page vierge, le premier prend le milieu.
    private var side: CGFloat { virgin ? 128 : size.isAccessibilitySize || wide == 0 ? 92 : min(92, (wide - T.s2 * 2 - T.s1 * 2) / 3 * 0.84) }

    var body: some View {
        let big = size.isAccessibilitySize, blank = big || virgin || waiting ? 0 : Folio.places - visits.count - (first ? 1 : 0)
        Rangs(columns: big || virgin ? 1 : 3, gap: T.s1, rowGap: big ? T.s4 : T.s1) {
            if waiting { ForEach(0..<(big ? 2 : Folio.places), id: \.self) { _ in place(name: "Un café") { Circle().fill(T.paperLo).frame(width: side - 8, height: side - 8) } } }
            ForEach(visits) { v in
                let lean = Encre(v.id).lean
                Button { open(v) } label: {
                    place(name: v.place.shortName) { CachetView(id: v.id, day: v.day, side: side, pale: v.status != .confirmed).offset(x: cos(lean) * 5, y: side * (1 - Cachet(v.id).foot)) } // de côté seulement : en bas, l'encre s'arrête à la même hauteur pour toutes les formes
                }
                .buttonStyle(PressStyle()).accessibilityElement(children: .ignore)
                .accessibilityLabel("\(v.place.shortName), \(Jour.full(v.day)), \(v.status.label)").accessibilityHint("Ouvre le café").accessibilityAddTraits(.isButton)
            }
            if first {
                Button(action: stamp) {
                    place(name: visits.isEmpty ? "Ton premier tampon" : "Le prochain") {
                        ZStack {
                            Circle().strokeBorder(T.cobalt.opacity(0.4), lineWidth: T.stroke)
                            Circle().inset(by: 6).strokeBorder(T.cobalt.opacity(0.25), lineWidth: 1)
                            Image("NavStamp").resizable().frame(width: 34, height: 34).foregroundStyle(T.cobalt)
                        }
                        .frame(width: side - 8, height: side - 8)
                    }
                }
                .buttonStyle(PressStyle()).accessibilityElement(children: .ignore).accessibilityLabel(visits.isEmpty ? "Prendre ton premier tampon" : "Prendre ton prochain tampon").accessibilityAddTraits(.isButton)
            }
            ForEach(0..<max(0, blank), id: \.self) { _ in place(name: " ") { Color.clear } .accessibilityHidden(true) }
        }
        .padding(.horizontal, T.s2).padding(.vertical, virgin ? T.s5 : T.s3)
        .frame(maxWidth: .infinity, alignment: .top)
        .background { T.paperHi.overlay(alignment: .leading) { PageFold() } }
    }
    private func place<Mark: View>(name: String, @ViewBuilder _ mark: () -> Mark) -> some View {
        VStack(spacing: T.s2) {
            mark().frame(width: side, height: side + 4, alignment: .bottom)
            Text(name).font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).multilineTextAlignment(.center).lineLimit(size.isAccessibilitySize ? nil : 2, reservesSpace: !size.isAccessibilitySize)
        }
        .frame(maxWidth: .infinity)
    }
}

private extension View {
    @ViewBuilder func lineLimit(_ n: Int?, reservesSpace: Bool) -> some View { if let n, reservesSpace { lineLimit(n, reservesSpace: true) } else { fixedSize(horizontal: false, vertical: true) } }
}

/// Les pages qu'on tourne : la courbure du système, qui suit le doigt. La page 0 est la plus récente ; les autres sont avant elle.
private struct Leaves<Page: View>: UIViewControllerRepresentable {
    let count: Int
    @Binding var at: Int
    @ViewBuilder let page: (Int) -> Page
    @Environment(\.accessibilityReduceMotion) private var still

    func makeCoordinator() -> Hand { Hand(self) }
    func makeUIViewController(context: Context) -> UIPageViewController {
        let book = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal)
        book.dataSource = context.coordinator; book.delegate = context.coordinator
        for g in book.gestureRecognizers { if g is UITapGestureRecognizer { g.isEnabled = false } else { g.delegate = context.coordinator } } // un toucher ouvre un café, il ne tourne pas la page
        book.view.backgroundColor = .clear; book.view.clipsToBounds = false
        book.setViewControllers([context.coordinator.leaf(at)], direction: .forward, animated: false)
        return book
    }
    func updateUIViewController(_ book: UIPageViewController, context: Context) {
        context.coordinator.book = self
        context.coordinator.follow(book)
    }

    final class Sheet: UIHostingController<Page> { var index = 0 }

    final class Hand: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate, UIGestureRecognizerDelegate {
        var book: Leaves
        private var turn: Folio.Turn
        init(_ book: Leaves) { self.book = book; turn = Folio.Turn(book.at) }
        /// Va à la page demandée ; celle qui tourne finit d'abord, puis on regarde si une autre a été demandée depuis.
        func follow(_ p: UIPageViewController) {
            let from = turn.shown
            guard let wanted = turn.go(to: book.at, of: book.count) else {
                if !turn.busy, let shown = p.viewControllers?.first as? Sheet { shown.rootView = book.page(shown.index) }
                return
            }
            if book.still {
                let fade = CATransition(); fade.type = .fade; fade.duration = DesignTokens.tChange
                p.view.layer.add(fade, forKey: "fondu")
            }
            p.setViewControllers([leaf(wanted)], direction: wanted < from ? .forward : .reverse, animated: !book.still) { [weak self, weak p] _ in
                self?.turn.land(on: wanted)
                DispatchQueue.main.async { if let self, let p { self.follow(p) } } // jamais depuis la fin de l'autre : le système s'y perd
            }
        }
        func leaf(_ i: Int) -> Sheet {
            let s = Sheet(rootView: book.page(i))
            s.index = i; s.view.backgroundColor = UIColor(T.paperHi)
            if #available(iOS 16.4, *) { s.safeAreaRegions = [] } // sous la barre, son contenu ne se décale pas
            return s
        }
        /// Jamais nil : la courbure du système plante si le doigt tire vers une page absente. Au bout du livre, le geste ne part pas (`under`).
        func pageViewController(_ p: UIPageViewController, viewControllerBefore c: UIViewController) -> UIViewController? { (c as? Sheet).map { leaf(min($0.index + 1, max($0.index, book.count - 1))) } }
        func pageViewController(_ p: UIPageViewController, viewControllerAfter c: UIViewController) -> UIViewController? { (c as? Sheet).map { leaf(max(0, $0.index - 1)) } }
        func pageViewController(_ p: UIPageViewController, willTransitionTo next: [UIViewController]) { turn.grab() }
        func pageViewController(_ p: UIPageViewController, didFinishAnimating done: Bool, previousViewControllers: [UIViewController], transitionCompleted: Bool) {
            guard let s = p.viewControllers?.first as? Sheet else { return }
            turn.land(on: s.index)
            guard transitionCompleted else { return follow(p) }
            Haptic.choice()
            book.at = s.index
        }
        /// Un geste de côté tourne la page ; de haut en bas, l'écran défile. « Réduire les animations » : les flèches suffisent.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return !book.still && abs(v.x) > abs(v.y) * 1.2 && turn.under(finger: v.x, of: book.count) != nil
        }
    }
}
