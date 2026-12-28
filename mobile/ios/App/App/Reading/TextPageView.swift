import SwiftUI

/// Méthode, horaires, confidentialité, conditions, mentions légales : le texte du site, mis en page pour être lu sur un téléphone.
struct TextPageView: View {
    let page: TextPage.Name
    let anchor: String?
    let active: Bool
    /// Dans une feuille (ReadingSheet) : une adresse du site s'y ouvre, ou rend faux ; l'écran dessous ne bouge pas.
    var follow: ((String) -> Bool)?
    @StateObject private var shelf = Shelf<TextPage>()
    @EnvironmentObject private var router: AppRouter
    @State private var placed = false

    var body: some View {
        ScrollViewReader { scroll in
            PageFrame(title: page.bar, active: active, read: { await shelf.load("api/pages/\(page.rawValue).json") }, titled: false) {
                ShelfGate(shelf: shelf) { text in
                    VStack(alignment: .leading, spacing: T.s2) {
                        PageTitle(text: text.title)
                        if let updated = text.updated { Text(updated).font(.footnote).foregroundStyle(T.muted) }
                    }
                    .foregroundStyle(T.cobalt)
                    VStack(alignment: .leading, spacing: T.s4) {
                        ForEach(Array(text.blocks.enumerated()), id: \.offset) { i, block in // un texte ne se réordonne pas : la place suffit
                            if let body = block.body { TextBlock(content: body).padding(.top, i > 0 && body.isHeading ? T.s4 : 0).id(block.id ?? "bloc-\(i)") }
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
}

/// Un texte du site par-dessus une feuille en cours (la connexion) : fermer rend cette feuille telle quelle. Un lien vers un autre texte s'empile ici ;
/// le reste s'ouvre dehors.
struct ReadingSheet: View {
    let path: String
    @State private var stack: [ClubScreen] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $stack) {
            page(ClubScreen(path), top: stack.isEmpty)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() }.foregroundStyle(T.cobalt) } }
                .navigationDestination(for: ClubScreen.self) { page($0, top: stack.last == $0) }
        }
        .tint(T.cobalt)
        .presentationDragIndicator(.visible)
    }
    @ViewBuilder private func page(_ screen: ClubScreen?, top: Bool) -> some View {
        if case .text(let name, let anchor) = screen { TextPageView(page: name, anchor: anchor, active: top, follow: follow) }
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
    var body: some View {
        switch content {
        case .heading(let spans): Text(spans.map(\.text).joined()).font(.title3.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        case .text(let spans): Paragraph(spans: spans)
        case .list(let items):
            VStack(alignment: .leading, spacing: T.s2) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: T.s2) {
                        Text("•").font(.body.bold()).foregroundStyle(T.tomate).accessibilityHidden(true)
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
    var body: some View {
        Text(spans.reduce(into: AttributedString()) { $0 += $1.styled }).font(.body).lineSpacing(3).foregroundStyle(T.cobalt).tint(T.cobalt).fixedSize(horizontal: false, vertical: true)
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
                .padding(.vertical, T.s3).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .bottom) { Hairline() }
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
                Button("Refuser") { set(false) }.buttonStyle(SmallAct(main: choice == false)).accessibilityAddTraits(choice == false ? .isSelected : [])
                Button("Accepter") { set(true) }.buttonStyle(SmallAct(main: choice == true)).accessibilityAddTraits(choice == true ? .isSelected : [])
            }
            .disabled(said == nil || failed || busy)
            if failed { Button("Réessayer") { busy = true; Task { show(await router.measure(nil)); busy = false } }.buttonStyle(SmallAct()).disabled(busy) }
        }
        .task { show(await router.measure(nil)) }
    }
    private func set(_ ok: Bool) {
        busy = true
        Haptic.choice()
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
