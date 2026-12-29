import SwiftUI

/// La racine du Passeport : un livret qu'on feuillette, posé sur la table avec son journal et sa planche ; plus bas, ce que garde la pochette.
struct PassportView: View {
    @ObservedObject var model: PassportModel
    let active: Bool
    let toTop: Int
    @EnvironmentObject private var router: AppRouter
    @State private var open: Passport.Slot?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if case .waiting = model.heard.shown { LivretShape() }
                    else { MemberGate(heard: model.heard, waiting: "Chargement de ton passeport", retry: model.retry, content: page) }
                }
                .padding(.horizontal, T.s3).padding(.top, T.s2).frame(maxWidth: .infinity, alignment: .leading)
                .background(GrainProbe()).id("haut")
            }
            .modifier(GrainScroll(active: active))
            .refreshable { await model.refresh() }
            .onChange(of: toTop) { _ in if active { withAnimation(Motion.change) { proxy.scrollTo("haut", anchor: .top) } } }
            .onChange(of: router.anchor) { a in if active, let a { proxy.scrollTo(a, anchor: .top) } } // pilote de debug ; le livret prend les noms de ses pages
        }
        .background(T.crema.ignoresSafeArea())
        .sheet(item: $open) { StickerSheet(slot: $0).environmentObject(router) }
        .onAppear { model.shown() }
        .onChange(of: model.life) { _ in LivretMemory.opened = false } // le prochain membre ouvrira le sien
    }

    private func page(_ p: Passport) -> some View {
        VStack(alignment: .leading, spacing: T.s5) {
            LivretView(passport: p, model: model, active: active) { open = $0 }.id(model.life).zIndex(1) // la page qui tourne passe devant ce qui est posé dessous
            PassportObjets(passport: p, stickers: model.stickers, store: router.store).id("planche")
            if !VillePage.shows(p), let next = p.next ?? p.goals.first.map({ ($0, $0.text) }) { // passeport vierge ou ville finie : le livret ne le montre pas
                NextSticker(goal: next.goal, text: next.text, side: 88) { open = $0 }.padding(.horizontal, T.s1)
            }
            Pochette(few: p.cafes < 5).padding(.horizontal, -T.s3).padding(.top, T.s2).id("suite")
        }
    }
}

/// L'invité : un passeport d'exemple, fermé, dit comme tel, sans un chiffre. Un cachet et un visa en dépassent ; dessous, l'invitation à ouvrir le sien.
struct GuestPassport: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .body) private var tall: CGFloat = 392

    var body: some View {
        VStack(alignment: .leading, spacing: T.s4) {
            book.accessibilityElement(children: .ignore).accessibilityAddTraits(.isHeader)
                .accessibilityLabel("Ton passeport café. Passeport d’exemple\u{00A0}: un livret fermé, d’où dépassent un cachet et le visa de Liège, avec le sticker First Sip.")
            Text("Un tampon par café visité, des stickers à collectionner quartier par quartier.").font(.body).fixedSize(horizontal: false, vertical: true)
            Button("Créer mon passeport") { router.passportSignIn() }.buttonStyle(ActStyle(main: true))
            Text("Gratuit, sans mot de passe à retenir. Déjà membre\u{00A0}? C’est le même bouton.").font(.footnote).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(T.cobalt)
        .onAppear { LivretMemory.opened = false } // le membre qui se connectera d'ici verra son livret s'ouvrir
    }

    private var book: some View {
        ZStack(alignment: .top) {
            if !size.isAccessibilitySize { slipped }
            cover.padding(.top, size.isAccessibilitySize ? 0 : 52)
        }
        .padding(.bottom, T.s4)
    }
    /// Glissés entre les pages : seul leur haut se voit.
    private var slipped: some View {
        HStack(alignment: .top) {
            CachetView(id: "exemple8", day: nil, side: 134, core: .bean).padding(.top, 6)
            Spacer(minLength: T.s2)
            StickerArt(path: "/brand/city-stamps/png/liege.png", side: 148).rotationEffect(.degrees(6)).padding(.top, -22)
        }
        .padding(.horizontal, T.s5)
    }
    private var cover: some View {
        BookCover {
            VStack(alignment: .leading, spacing: T.s3) {
                HStack(alignment: .top, spacing: T.s2) {
                    VStack(alignment: .leading, spacing: T.s3) {
                        Text("Where’s Coffee?").font(.subheadline.bold())
                        PosterFit("Ton", tone: .cobalt, cap: 44, lines: 1...1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !size.isAccessibilitySize { Image(decorative: "Sticker-01-first-sip").resizable().scaledToFit().frame(width: 92, height: 92).rotationEffect(.degrees(9)) }
                }
                PosterFit("passeport café", tone: .cobalt, cap: 44, lines: 2...2)
                Spacer(minLength: T.s2)
                Image(decorative: "WQuestion").resizable().scaledToFit().frame(maxWidth: 172, maxHeight: 129).frame(maxWidth: .infinity)
            }
            .multilineTextAlignment(.leading).padding(.vertical, T.s2)
        }
        .frame(height: size.isAccessibilitySize ? nil : min(tall, 560))
        .background { T.espresso.opacity(0.2).offset(y: 5) }
        .overlay(alignment: .bottomTrailing) { TapedTitle("Passeport d’exemple", tilt: -3, size: .points(16)).offset(x: -T.s2, y: 18) }
    }
}

/// Un écran du Passeport, posé sur n'importe quelle pile.
struct PassportDestination: View {
    let screen: PassportScreen
    let active: Bool
    @ObservedObject var model: PassportModel
    @EnvironmentObject private var router: AppRouter
    var body: some View { content.id(screen) } // le même écran, demandé avec un autre filtre, repart de celui-ci
    @ViewBuilder private var content: some View {
        switch screen {
        case .journal(let filter): JournalScreen(filter: filter, active: active, passport: model)
        case .board(let view): BoardScreen(view: view, active: active, model: model)
        case .month(let month): MonthScreen(active: active, passport: model, month: month)
        case .year: YearScreen(active: active, passport: model)
        case .document: DocumentScreen(active: active, passport: model)
        case .fill(let city): FillScreen(city: city ?? API.city, active: active, passport: model, model: router.write)
        case .city(let slug): CityScreen(slug: slug, active: active, model: model)
        }
    }
}
