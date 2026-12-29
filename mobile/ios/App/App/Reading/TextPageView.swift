import SwiftUI

/// Méthode, horaires, confidentialité, conditions, mentions légales : le texte du site, mis en page pour être lu sur un téléphone.
struct TextPageView: View {
    let page: TextPage.Name
    let anchor: String?
    let active: Bool
    /// Dans une feuille (ReadingSheet) : une adresse du site s'y ouvre, ou rend faux ; l'écran dessous ne bouge pas.
    var follow: ((String) -> Bool)?
    /// Dans une feuille : la croix qui la ferme, et le nom du texte d'où l'on vient quand on en a ouvert un autre.
    var close: (() -> Void)?
    var back: String?
    @StateObject private var shelf = Shelf<TextPage>()
    @EnvironmentObject private var router: AppRouter
    @State private var placed = false
    /// La méthode se raconte : un dessin, un trait de feutre, des titres scotchés. Un texte légal a la même page, sans eux.
    private var told: Bool { page == .method }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TextHead(title: shelf.value?.title ?? (told ? "Notre méthode" : page.bar), updated: shelf.value?.updated, told: told)
                    VStack(alignment: .leading, spacing: T.s4) { ShelfGate(shelf: shelf) { text in blocks(text, scroll) } }
                        .padding(.top, told ? T.s5 : T.s4)
                }
                .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s6)
                .frame(maxWidth: .infinity, alignment: .leading).background(GrainProbe())
            }
            .modifier(GrainScroll(active: active && close == nil)) // sous une feuille, la barre ne bouge pas
            .refreshable { router.reread(); await read() }
            .task(id: [active, router.signedIn, router.rereads] as [AnyHashable]) { if active { await read() } }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in if active { router.reread() } }
            .background(T.crema.ignoresSafeArea())
            .modifier(TextTop(title: page.bar, close: close, back: back))
            .onChange(of: anchor) { if let at = $0 { withAnimation(Motion.change) { scroll.scrollTo(at, anchor: .top) } } }
        }
        // Un lien du site s'ouvre dans l'app ; un autre, une adresse e-mail comprise, dehors.
        .environment(\.openURL, OpenURLAction { url in
            guard let path = SitePath.of(url) else { return .systemAction }
            if let follow { return follow(path) ? .handled : .systemAction }
            router.visit(url)
            return .handled
        })
    }
    private func read() async { await shelf.load("api/pages/\(page.rawValue).json") }

    private func blocks(_ text: TextPage, _ scroll: ScrollViewProxy) -> some View {
        let heads = text.blocks.indices.filter { text.blocks[$0].body?.isHeading == true }
        return VStack(alignment: .leading, spacing: T.s4) {
            ForEach(Array(text.blocks.enumerated()), id: \.offset) { i, block in // un texte ne se réordonne pas : la place suffit
                if let body = block.body {
                    TextBlock(content: body, told: told, taped: (heads.firstIndex(of: i) ?? 0) % 3 == 0, lead: told && i == 0).padding(.top, i > 0 && body.isHeading ? T.s4 : 0).id(block.id ?? "bloc-\(i)")
                }
            }
        }
        .textSelection(.enabled)
        .onAppear {
            guard let anchor, !placed else { return }
            placed = true
            Task { try? await Task.sleep(nanoseconds: 100_000_000); scroll.scrollTo(anchor, anchor: .top) } // la page se mesure d'abord
        }
    }
}

/// Le haut du texte : dans un onglet, le retour ; dans une feuille, la croix, et le retour quand un texte en a ouvert un autre.
private struct TextTop: ViewModifier {
    let title: String
    let close: (() -> Void)?
    let back: String?
    func body(content: Content) -> some View {
        if let close {
            if let back { content.screenTop(back: back, title: title) { shut(close) } }
            else { content.screenTop(back: nil, title: title) { shut(close) }.accessibilityAction(.escape, close) }
        } else { content.screenTop(title: title) }
    }
    private func shut(_ act: @escaping () -> Void) -> some View {
        Button(action: act) { KitIcon(.close, size: 22).frame(width: T.tap, height: T.tap).contentShape(Rectangle()) }.accessibilityLabel("Fermer")
    }
}

/// Le titre, en très grand, et sa date.
private struct TextHead: View {
    let title: String, updated: String?
    let told: Bool
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            PosterFit(title, cap: told ? 58 : 48).topTitle()
            HStack(alignment: .top, spacing: T.s3) { // le grain a sa place sous le titre : il ne touche aucune lettre, quelle que soit la coupe
                VStack(alignment: .leading, spacing: T.s3) {
                    if told { Scribble(.underline, width: 196, tone: .crema, delay: 0.6).padding(.leading, 2) }
                    if let updated { Text(updated).font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if told, !size.isAccessibilitySize { GrainView(.discover).frame(width: 116).accessibilityHidden(true) }
            }
        }
        .padding(.top, told && !size.isAccessibilitySize ? T.s2 : 0)
        .padding(.bottom, told && !size.isAccessibilitySize ? -T.s3 : 0) // le dessin a déjà sa marge en bas : le chapeau remonte dessous
        // Le grain a un sol : un filet à la hauteur de ses pieds, d'une marge à l'autre. Sans lui, il flottait entre la date et la première section.
        .overlay(alignment: .bottom) { if told, !size.isAccessibilitySize { Rectangle().fill(T.cobalt).frame(height: T.stroke).accessibilityHidden(true) } }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Un texte du site par-dessus une feuille en cours (la connexion) : fermer rend cette feuille telle quelle. Un lien vers un autre texte s'empile ici ;
/// le reste s'ouvre dehors.
struct ReadingSheet: View {
    let path: String
    @State private var stack: [ClubScreen] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $stack) {
            page(ClubScreen(path), top: stack.isEmpty, back: nil)
                .navigationDestination(for: ClubScreen.self) { page($0, top: stack.last == $0, back: before($0)) }
        }
        .tint(T.cobalt)
        .overlay(alignment: .top) { SheetHandle().padding(.top, T.s2) }
        .presentationDragIndicator(.hidden).squareSheet()
    }
    @ViewBuilder private func page(_ screen: ClubScreen?, top: Bool, back: String?) -> some View {
        if case .text(let name, let anchor) = screen { TextPageView(page: name, anchor: anchor, active: top, follow: follow, close: { dismiss() }, back: back) }
    }
    /// Le nom du texte d'avant, dans cette pile.
    private func before(_ screen: ClubScreen) -> String {
        let n = stack.firstIndex(of: screen) ?? 0
        guard case .text(let name, _)? = n > 0 ? stack[n - 1] : ClubScreen(path) else { return Previous.plain }
        return name.bar
    }
    private func follow(_ path: String) -> Bool {
        guard let next = ClubScreen(path), case .text = next else { return false }
        if stack.last ?? ClubScreen(self.path) != next { stack.append(next) }
        return true
    }
}

private extension TextPage.Body { var isHeading: Bool { if case .heading = self { true } else { false } } }

private struct TextBlock: View {
    let content: TextPage.Body
    let told: Bool
    /// Un titre sur trois est scotché, les autres sont des onglets : jamais trois papiers de travers à la fois.
    let taped: Bool
    /// Le chapeau : la première phrase, plus grande.
    let lead: Bool
    /// Le point d'une liste suit la taille du texte.
    @ScaledMetric(relativeTo: .body) private var dot: CGFloat = 7
    var body: some View {
        switch content {
        case .heading(let spans) where told && !taped: InkHead(spans.map(\.text).joined()) // l'intertitre de toute l'app ; le cartouche Cobalt doublait le titre scotché
        case .heading(let spans) where told: TapedTitle(spans.map(\.text).joined(), size: .points(23))
        case .heading(let spans): Text(spans.map(\.text).joined()).font(.section).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        case .text(let spans): Paragraph(spans: spans, lead: lead)
        case .list(let items):
            VStack(alignment: .leading, spacing: T.s2) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                        Circle().fill(T.cobalt).frame(width: dot, height: dot).alignmentGuide(.firstTextBaseline) { $0[.bottom] + dot * 3 / 7 }.accessibilityHidden(true)
                        Paragraph(spans: item)
                    }
                }
            }
        case .table(let caption, let head, let rows): TextTable(caption: caption, head: head, rows: rows)
        case .consent: ConsentChoice()
        }
    }
}

private struct Paragraph: View {
    let spans: [TextPage.Span]
    var lead = false
    var body: some View {
        Text(spans.reduce(into: AttributedString()) { $0 += $1.styled }).font(lead ? .title3.weight(.semibold) : .body).lineSpacing(lead ? 3 : 5).foregroundStyle(T.cobalt).tint(T.cobalt).fixedSize(horizontal: false, vertical: true)
    }
}

private extension TextPage.Span {
    var styled: AttributedString {
        var s = AttributedString(text), intent = InlinePresentationIntent()
        if strong == true { intent.insert(.stronglyEmphasized) }
        if em == true { intent.insert(.emphasized) }
        if code == true { intent.insert(.code) }
        if !intent.isEmpty { s.inlinePresentationIntent = intent }
        if let href, let url = href.hasPrefix("/") ? SitePath.url(href) : URL(string: href) {
            s.link = url
            s.underlineStyle = .single // dans une phrase, la couleur ne suffit pas à dire un lien
        }
        return s
    }
}

/// Un tableau ne tient pas sur un téléphone : chaque ligne devient un petit groupe, chaque cellule sous son intitulé.
private struct TextTable: View {
    let caption: String?
    let head: [String]
    let rows: [[[TextPage.Span]]]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let caption { Text(caption).font(.subheadline.bold()).foregroundStyle(T.cobalt).padding(.bottom, T.s2).accessibilityAddTraits(.isHeader) }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: T.s2) {
                    ForEach(Array(row.enumerated()), id: \.offset) { i, cell in
                        VStack(alignment: .leading, spacing: 2) {
                            if i > 0, i < head.count, !head[i].isEmpty { Text(head[i]).font(.footnote).foregroundStyle(T.muted) }
                            if i == 0 { Paragraph(spans: cell).bold() } else { Paragraph(spans: cell) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .top) { T.cobalt.frame(height: 2) }
            }
        }
    }
}

/// La mesure d'audience du site. Le choix vit dans la webview, là où la mesure se fait ; l'app le lit et le change par le code du site (analytics.ts).
private struct ConsentChoice: View {
    @EnvironmentObject private var router: AppRouter
    /// nil : pas encore lu.
    @State private var said: String?
    @State private var choice: Bool?
    @State private var busy = false
    /// Pas de réponse de la page du site : le choix reste inconnu, on ne le présente pas comme refusé.
    @State private var failed = false
    var body: some View {
        VStack(alignment: .leading, spacing: T.s3) {
            Text(said ?? "Ton choix se charge.").font(.body.bold()).foregroundStyle(T.cobalt)
            Flow(spacing: T.s2) {
                FilterChip(label: "Refuser", on: choice == false) { set(false) }
                FilterChip(label: "Accepter", on: choice == true) { set(true) }
            }
            .disabled(said == nil || failed || busy)
            if failed { Button("Réessayer") { busy = true; Task { show(await router.measure(nil)); busy = false } }.buttonStyle(SmallAct()).disabled(busy) }
        }
        .task { show(await router.measure(nil)) }
    }
    private func set(_ ok: Bool) {
        busy = true
        Task { show(await router.measure(ok)); busy = false; if let said { UIAccessibility.post(notification: .announcement, argument: said) } }
    }
    private func show(_ now: String?) {
        failed = now == nil
        choice = now == "oui" ? true : now == "non" ? false : nil
        said = switch now { case "oui": "Tu as accepté."; case "non": "Tu as refusé."; case "": "Tu n’as pas encore choisi."; default: "Ton choix n’a pas pu être lu. Réessaie dans un instant." }
    }
}

private extension AppRouter {
    /// « oui », « non », « » (pas encore choisi) ; nil : la webview ne répond pas. Un refus peut recharger la page du site : le choix se relit après.
    func measure(_ wanted: Bool?) async -> String? {
        if let wanted {
            guard await siteBack() else { return nil }
            while writing { try? await Task.sleep(nanoseconds: 200_000_000) } // un refus recharge la page : il couperait l'envoi qui passe par elle
            _ = await call("const b = document.createElement('button'); b.hidden = true; b.dataset.consentSet = ok ? 'oui' : 'non'; document.body.append(b); b.click(); b.remove(); return {};", arguments: ["ok": wanted], within: 3)
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        guard await siteBack() else { return nil }
        return await call("let c = null; try { c = JSON.parse(localStorage.getItem('wc:mesure') ?? 'null'); } catch (e) {} return { now: c && Date.now() - c.at < 182 * 864e5 ? (c.ok ? 'oui' : 'non') : '' };", arguments: [:])?["now"] as? String
    }
}
