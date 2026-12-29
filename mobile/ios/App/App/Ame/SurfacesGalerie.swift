#if DEBUG
import ActivityKit
#if SURFACES_MESSAGES
import Messages
#endif
import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

// Les surfaces hors de l'app, pour la recette et ses captures (mobile/ios/tests/recette-surfaces.sh). Un build Debug seulement.
//   -WCSurface widgets|stickers|verrouille|tour|imessage|partage   les vues seules, aux tailles d'iOS ; « :sombre », « :teinte » ou « :veille » change le tirage
//   -WCSurfacePage 2                                               la page à montrer
//   -WCSurfaceEtat /chemin/du/Mac.txt                              y écrit le nombre de pages, une fois la page à l'écran (0 : cette surface n'a pas de vue ici)
//   -WCPlanche pleine|une|vide|perdue                              écrit une planche inventée pour les widgets et iMessage. Que des stickers publics.
//   -WCTour marche|presque|fini|perime|double|arret                lance, ou arrête, une vraie activité en direct
//   -WCAvis 1                                                      demande l'autorisation, puis programme trois vraies notifications, dix secondes plus tard
// Le teinté exact vient d'iOS : ici il est simulé, la preuve est la capture de l'écran d'accueil (tests/surfaces).

/// Posé sur la coque. Ne montre rien sans argument.
struct SurfacesReglages: View {
    private let args = UserDefaults.standard
    private enum Issue { case fait(String), refus(String) }
    @State private var issue: Issue?

    var body: some View {
        ZStack {
            if let surface = args.string(forKey: "WCSurface") {
                SurfacesGalerie(surface: surface, page: max(1, args.integer(forKey: "WCSurfacePage"))) { dire($0) }
            }
            switch issue {
            case .fait(let quoi)?: phrase(quoi).accessibilityIdentifier("surface-prete")
            case .refus(let quoi)?: phrase(quoi).accessibilityIdentifier("surface-refus") // la capture d'échec montre la raison
            case nil: EmptyView()
            }
        }
        .task { issue = await reglage() }
    }
    private func phrase(_ quoi: String) -> some View { Text(quoi).font(.headline).padding().background(T.crema).foregroundStyle(T.espresso) }

    private func dire(_ pages: Int) {
        guard let chemin = args.string(forKey: "WCSurfaceEtat") else { return }
        try? String(pages).write(toFile: chemin, atomically: false, encoding: .utf8)
    }

    /// Ce qui a été fait, ou ce qui l'a empêché. nil : rien de demandé.
    @MainActor private func reglage() async -> Issue? {
        if let planche = args.string(forKey: "WCPlanche") {
            await Ouverture.finie()
            // L'app écrit la planche du compte (vide pour un invité) quand le réseau répond : on repasse après elle pendant trois secondes.
            let voulue = PlancheInventee.livre(planche)
            for tour in 0..<6 {
                let lue = StickerBook.load()
                if tour == 0 || lue?.stickers != voulue.stickers || lue?.next != voulue.next {
                    guard let data = try? JSONEncoder().encode(voulue), StickerBook.save(data) else { return .refus("Le trousseau partagé refuse la planche : app sans signature") }
                    WidgetCenter.shared.reloadAllTimelines()
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            return .fait("Planche : \(planche)")
        }
        if let tour = args.string(forKey: "WCTour") {
            guard #available(iOS 16.2, *) else { return .refus("Pas d’activité en direct avant iOS 16.2") }
            await Ouverture.finie() // iOS refuse une activité demandée avant que l'app soit au premier plan
            do { return .fait(try await TourInvente.lancer(tour)) } catch { return .refus("Tour refusé : \(error.localizedDescription)") }
        }
        if args.string(forKey: "WCAvis") != nil {
            await Ouverture.finie()
            do { try await AvisInventes.programmer(); return .fait("Trois notifications") } catch { return .refus("Notifications refusées : \(error.localizedDescription)") }
        }
        return nil
    }
}

/// Les mots et les dessins des vraies notifications, sur un bon inventé et le premier café de la liste.
private enum AvisInventes {
    @MainActor static func programmer() async throws {
        let centre = UNUserNotificationCenter.current()
        guard try await centre.requestAuthorization(options: [.alert, .sound]) else { throw CocoaError(.featureUnsupported) }
        let fin = ISO8601DateFormatter().string(from: Date().addingTimeInterval(6 * 86400))
        let bon = Rappel.bons([Rappel.Bon(["title": "Un latte offert", "cafeName": "un café d’essai", "endsAt": fin])].compactMap { $0 }, now: Date()).first
        let jour = Rappel.daily(from: Date(), skipSaturday: false).first
        var avis: [(String, UNNotificationContent)] = []
        if let jour { avis.append(("jour", Reminders.content(jour.title, jour.body, nil, .pause))) }
        if let bon { avis.append(("bon", Reminders.content(bon.title, bon.body, nil, .bon))) }
        if let cafe = AppRouter.shared.store.cafes.first { let mots = cafe.notice(nil); avis.append(("proche", Reminders.content(mots.title, mots.body, nil, .proche))) }
        for (rang, (nom, contenu)) in avis.enumerated() {
            try await centre.add(UNNotificationRequest(identifier: "essai-\(nom)", content: contenu, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 10 + Double(rang) * 2, repeats: false)))
        }
    }
}

/// L'animation d'ouverture joue dans sa propre fenêtre, au-dessus de tout : une capture prise avant sa fin ne montrerait qu'elle.
private enum Ouverture {
    @MainActor static func finie() async {
        for essai in 0..<150 {
            if essai > 2, !LaunchIntro.shared.isUp, UIApplication.shared.applicationState == .active { return }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }
}

private enum PlancheInventee {
    private static let publics = [("Outremeuse", "07-outremeuse"), ("Weekend café", "28-weekend-cafe"), ("Premier tampon", "36-premier-tampon"), ("Pépites", "22-pepites"), ("Flat White", "38-flat-white"),
                                  ("Café d’abord", "14-cafe-dabord"), ("Moka", "16-moka"), ("Matcha Club", "18-matcha-club"), ("Liège · Bronze", "02-bronze-5")]

    static func livre(_ etat: String) -> StickerBook {
        var book = StickerBook()
        if etat != "vide" {
            // « perdue » : des adresses qui ne répondent pas, comme un dessin jamais téléchargé.
            let tous = publics.map { StickerBook.Sticker(name: $0.0, art: etat == "perdue" ? "/brand/stickers/png/absent-\($0.1).png" : "/brand/stickers/png/\($0.1).png") }
            book.stickers = etat == "une" ? Array(tous.prefix(1)) : tous
            book.total = book.stickers.count
            book.next = .init(name: "Centre", left: etat == "une" ? 1 : 2, cafe: true)
        }
        return book
    }
}

@available(iOS 16.2, *)
private enum TourInvente {
    private struct Coupees: LocalizedError { var errorDescription: String? { "activités en direct coupées dans Réglages" } }

    @MainActor static func lancer(_ etat: String) async throws -> String {
        for activity in Activity<TourAttributes>.activities { await activity.end(nil, dismissalPolicy: .immediate) }
        guard etat != "arret" else { return "Tour arrêté" }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw Coupees() }
        let quand: Date? = etat == "perime" ? Date().addingTimeInterval(6) : nil
        try demander("Outremeuse", Self.etat(etat), quand)
        if etat == "double" { try demander("Centre", Self.etat("presque"), nil) } // deux activités : iOS peut réduire l'une à sa forme minimale
        return "Tour : \(etat)"
    }
    private static func demander(_ label: String, _ state: TourState, _ stale: Date?) throws {
        let page = Site.base.appendingPathComponent("fr/coffee-tour/")
        _ = try Activity.request(attributes: TourAttributes(label: label, url: page), content: ActivityContent(state: state, staleDate: stale), pushType: nil)
    }
    static func etat(_ etat: String) -> TourState {
        switch etat {
        case "presque": TourState(done: 4, total: 5, next: .init(name: "Constantin Café", url: Site.base))
        case "fini": TourState(done: 5, total: 5, next: nil)
        default: TourState(done: 2, total: 5, next: .init(name: "La Caféière", url: Site.base))
        }
    }
}

// MARK: Les vues seules

private struct SurfacesGalerie: View {
    let piece: String, rendu: Rendu, page: Int
    let prete: (Int) -> Void

    init(surface: String, page: Int, prete: @escaping (Int) -> Void) {
        let mots = surface.split(separator: ":").map(String.init)
        piece = mots.first ?? ""; self.page = page; self.prete = prete
        switch mots.dropFirst().first { case "sombre": rendu = .nuit; case "teinte": rendu = .teinte; case "veille": rendu = .veille; default: rendu = .jour }
    }

    private var pages: [AnyView] {
        switch piece {
        case "widgets": return groupes([.proximite, .proximiteEtats])
        case "stickers": return groupes([.collection, .collectionGrand, .collectionEtats])
        case "verrouille": return groupes([.verrou])
        case "partage": return [AnyView(PartagePage())]
        #if SURFACES_TOUR
        case "tour": return TourPages.toutes
        #endif
        #if SURFACES_MESSAGES
        case "imessage": return MessagesPages.toutes
        #endif
        default: return []
        }
    }
    private func groupes(_ tous: [WidgetsGalerie.Groupe]) -> [AnyView] { tous.map { AnyView(WidgetsGalerie(groupe: $0, rendu: rendu)) } }

    var body: some View {
        let pages = pages
        Entier { if pages.isEmpty { Text("« \(piece) » n’a pas de vue seule dans l’app.").padding() } else { pages[min(page, pages.count) - 1] } }
            .background((rendu == .jour ? Color(white: 0.8) : Color(white: 0.12)).ignoresSafeArea())
            .environment(\.renduImpose, rendu).environment(\.colorScheme, rendu == .jour ? .light : .dark)
            .statusBarHidden()
            .task { await Ouverture.finie(); prete(pages.count) }
    }
}

/// À la taille exacte tant que tout tient ; une page plus haute que l'écran se réduit d'un bloc, sans rien couper.
private struct Entier<Page: View>: View {
    @ViewBuilder let page: Page
    @State private var taille = CGSize.zero
    var body: some View {
        GeometryReader { g in
            page.fixedSize()
                .background(GeometryReader { p in Color.clear.onAppear { taille = p.size }.onChange(of: p.size) { taille = $0 } })
                .scaleEffect(taille.height > 0 ? min(1, g.size.height / taille.height, g.size.width / taille.width) : 1)
                .position(x: g.size.width / 2, y: g.size.height / 2)
        }
    }
}

/// Ce qui sort vraiment vers WhatsApp : chaque dessin passe par l'encodeur du partage, est relu par iOS, puis posé sur un fond clair, une bulle,
/// un fond sombre et un damier. Un halo, un trou ou un fond blanc s'y voit.
private struct PartagePage: View {
    private struct Sortie: Identifiable { let id: String, image: UIImage, octets: Int }
    private static let dessins = ["outremeuse", "weekend", "tampon", "pepites", "flatwhite", "cafedabord"]
    @State private var sorties: [Sortie] = []

    var body: some View {
        VStack(spacing: 12) {
            if sorties.count < Self.dessins.count { Text("Il manque \(Self.dessins.count - sorties.count) dessins : absents de l’extension, ou refusés par l’encodeur.").foregroundStyle(Color.black) }
            ForEach(sorties) { s in
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { fond in
                        Image(uiImage: s.image).resizable().scaledToFit().frame(width: 84, height: 84).background { if fond == 3 { Damier() } else { [Color.white, Color(red: 0.85, green: 0.98, blue: 0.82), Color(white: 0.09)][fond] } }
                    }
                }
                .overlay(alignment: .bottomTrailing) { Text("\(s.octets / 1024) Ko").font(.caption2.bold()).padding(3).background(Color.white).foregroundStyle(Color.black) }
            }
        }
        .padding(12).frame(width: 376).frame(minHeight: 600)
        .onAppear { sorties = Self.dessins.compactMap(Self.passer) }
    }

    private static func passer(_ nom: String) -> Sortie? {
        let cote = WhatsAppPaper.side
        guard let dessin = UIImage(named: "Exemple-\(nom)", in: Charte.paquet, compatibleWith: nil)?.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: cote, height: cote, bitsPerComponent: 8, bytesPerRow: cote * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let k = min(CGFloat(cote) / CGFloat(dessin.width), CGFloat(cote) / CGFloat(dessin.height)), w = CGFloat(dessin.width) * k, h = CGFloat(dessin.height) * k
        ctx.interpolationQuality = .high
        ctx.draw(dessin, in: CGRect(x: (CGFloat(cote) - w) / 2, y: (CGFloat(cote) - h) / 2, width: w, height: h))
        guard let raw = ctx.data else { return nil }
        let rgba = [UInt8](UnsafeRawBufferPointer(start: raw, count: cote * cote * 4))
        guard let webp = StickerWebP.encode(premultiplied: rgba, width: cote, height: cote), let relu = UIImage(data: webp) else { return nil }
        return Sortie(id: nom, image: relu, octets: webp.count)
    }

    private struct Damier: View {
        var body: some View {
            Canvas { c, s in
                c.fill(Path(CGRect(origin: .zero, size: s)), with: .color(.white))
                for i in 0..<Int(s.width / 7 + 1) { for j in 0..<Int(s.height / 7 + 1) where (i + j) % 2 == 0 { c.fill(Path(CGRect(x: CGFloat(i) * 7, y: CGFloat(j) * 7, width: 7, height: 7)), with: .color(Color(white: 0.78))) } }
            }
        }
    }
}

#if SURFACES_TOUR
/// Le ticket du Coffee Tour. Demande que Widget/TourActivity.swift soit aussi dans la cible App ; d'ici là, `-WCTour` montre le vrai.
@MainActor private enum TourPages {
    static var toutes: [AnyView] {
        guard #available(iOS 16.2, *) else { return [AnyView(Text("iOS 16.2"))] }
        return [AnyView(tickets(veille: false)), AnyView(ilots), AnyView(tickets(veille: true))]
    }
    @available(iOS 16.2, *) private static var etats: [(id: Int, state: TourState, stale: Bool)] { [(0, TourInvente.etat("marche"), false), (1, TourInvente.etat("presque"), false), (2, TourInvente.etat("marche"), true), (3, TourInvente.etat("fini"), false)] }

    @available(iOS 16.2, *) private static func tickets(veille: Bool) -> some View {
        VStack(spacing: 14) {
            ForEach(etats, id: \.id) { e in
                TourLockScreen(label: "Outremeuse", state: e.state, moment: TourMoment(e.state, stale: e.stale)).frame(width: 371).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
        }
        .padding(14).environment(\.isLuminanceReduced, veille)
    }
    @available(iOS 16.2, *) private static var ilots: some View {
        VStack(spacing: 14) {
            ForEach(etats, id: \.id) { e in
                TourIsland(label: "Outremeuse", state: e.state, moment: TourMoment(e.state, stale: e.stale)).padding(16).frame(width: 371).background(Color.black).clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
            }
        }
        .padding(14)
    }
}
#endif

#if SURFACES_MESSAGES
/// La planche dans Messages, dans les états qu'un simulateur n'obtient pas (hors ligne). Demande que Stickers/PlancheView.swift soit aussi dans la cible App.
@MainActor private enum MessagesPages {
    static var toutes: [AnyView] {
        [AnyView(VStack(spacing: 14) { volet(.empty); volet(.broken(offline: true)) }), AnyView(VStack(spacing: 14) { volet(.empty, refuse: true); volet(.broken(offline: false)) }),
         AnyView(volet(.empty, grand: true)), AnyView(volet(.broken(offline: true), grand: true)), AnyView(volet(.waiting, grand: true))]
    }
    private static func volet(_ stage: Planche.Stage, grand: Bool = false, refuse: Bool = false) -> some View {
        let planche = Planche()
        planche.stage = stage; planche.big = grand; planche.refused = refuse
        return PlancheView(planche: planche, browser: MSStickerBrowserView()).frame(width: 390, height: grand ? 740 : 340).clipped()
    }
}
#endif
#endif
