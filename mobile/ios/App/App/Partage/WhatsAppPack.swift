import SwiftUI
import UIKit

// « Mes stickers pour WhatsApp » : les stickers obtenus, rangés en lots que WhatsApp accepte, un lot à la fois (github.com/WhatsApp/stickers).
// L'écran ne montre un lot que si WhatsApp est là pour le recevoir. Sinon, il n'y a ni lot ni famille à choisir : le sticker d'où l'on vient, et son
// image à partager. Ce que WhatsApp fait du lot une fois ouvert se vérifie sur un vrai iPhone : l'écran n'en promet rien de plus que « ajouter ».

enum WhatsApp {
    enum Outcome { case opened, missing, drawings, failed }
    private static let door = URL(string: "whatsapp://")!, pack = URL(string: "whatsapp://stickerPack")!

    /// Le schéma est déclaré dans Info.plist (LSApplicationQueriesSchemes).
    /// `-WCWhatsApp YES` ou `NO` au lancement d'un build Debug : photographier les deux états sur un simulateur, qui n'a pas WhatsApp.
    /// L'envoi, lui, n'est jamais simulé : sans WhatsApp, il échoue et l'écran le dit.
    @MainActor static var installed: Bool {
        #if DEBUG
        if UserDefaults.standard.object(forKey: "WCWhatsApp") != nil { return UserDefaults.standard.bool(forKey: "WCWhatsApp") }
        #endif
        return UIApplication.shared.canOpenURL(door)
    }

    /// Tout le lot, ou rien : un dessin qui manque ne le raccourcit jamais en silence. Le presse-papiers n'est touché qu'au dernier moment.
    @MainActor static func add(_ lot: StickerLot, from passport: PassportModel) async -> Outcome {
        guard installed else { return .missing }
        let life = passport.life
        guard let drawings = await drawings(lot, from: passport) else { return .drawings }
        guard let paper = await Task.detached(priority: .userInitiated, operation: { sealed(lot, drawings) }).value,
              life == passport.life, !Task.isCancelled else { return .failed }
        // Pour cet iPhone seulement, et une minute : la même règle que le code officiel.
        UIPasteboard.general.setItems([[WhatsAppPaper.type: paper]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)])
        return await UIApplication.shared.open(pack) ? .opened : .failed
    }

    @MainActor private static func drawings(_ lot: StickerLot, from passport: PassportModel) async -> [Data]? {
        var out: [Data] = []
        for start in stride(from: 0, to: lot.stickers.count, by: 4) { // quatre à la fois
            guard !Task.isCancelled else { return nil }
            let some = Array(lot.stickers[start..<min(start + 4, lot.stickers.count)])
            let tasks = some.map { sticker in Task { @MainActor in await StickerImage.png(sticker, from: passport) } }
            for task in tasks {
                guard let png = await task.value else { tasks.forEach { $0.cancel() }; return nil }
                out.append(png)
            }
        }
        return out
    }

    private static func sealed(_ lot: StickerLot, _ drawings: [Data]) -> Data? {
        let webp = drawings.compactMap { png in autoreleasepool { StickerImage.webp(png) } }
        guard let first = drawings.first, let tray = StickerImage.tray(first) else { return nil }
        return try? WhatsAppPaper.data(lot, tray: tray, webp: webp)
    }
}

// MARK: L'écran

/// La pochette du lot, comme elle pendrait à côté de la caisse. `first` : le sticker d'où l'on vient ; son lot s'ouvre en premier.
struct WhatsAppPackView: View {
    @ObservedObject var passport: PassportModel
    let first: StickerObtenu
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var chosen: String?
    /// WhatsApp est là. Donné par l'écran d'avant, pour que la bonne page s'ouvre du premier coup, puis relu ici.
    @State private var ready: Bool
    @State private var busy = false
    /// Le sticker qui part en image.
    @State private var sending: String?
    @State private var trouble: String?
    @State private var job: Task<Void, Never>?

    init(passport: PassportModel, first: StickerObtenu, ready: Bool) { self.passport = passport; self.first = first; _ready = State(initialValue: ready) }

    /// Le lot du sticker touché d'abord.
    private var lots: [StickerLot] {
        let all = StickerLot.lots(passport.obtained), its = all.filter { $0.stickers.contains { $0.art == first.art } }
        return its + all.filter { lot in !its.contains(lot) }
    }

    var body: some View {
        let lots = lots, lot = lots.first { $0.id == chosen } ?? lots.first
        Group { if !ready { alone } else if let lot { shelf(lots, lot) } else { few } }
            .overlay(alignment: .topTrailing) { CloseCut { dismiss() }.padding(T.s4) }
            .environment(\.shellTab, nil)
            .onAppear { ready = WhatsApp.installed }
            .onDisappear { job?.cancel() } // fermée en route : WhatsApp ne s'ouvre pas tout seul
            .onChange(of: phase) { if $0 == .active { ready = WhatsApp.installed } } // installée entre-temps
    }

    private func shelf(_ lots: [StickerLot], _ lot: StickerLot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s4) {
                PosterFit("Mes stickers\npour WhatsApp", tone: .cobalt, cap: 60, lines: 1...2).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, T.s4).padding(.top, 72)
                // Avant la pochette : sous trente stickers, un message ne se verrait pas.
                if let trouble {
                    Label(trouble, kit: .alert).font(.subheadline.weight(.semibold)).foregroundStyle(T.miel).padding(.horizontal, T.s4)
                } else {
                    Text("Tu confirmes l’ajout dans WhatsApp. Le lot y reste\u{00A0}: tes prochains stickers feront un nouveau lot.")
                        .font(.subheadline).foregroundStyle(T.crema).fixedSize(horizontal: false, vertical: true).padding(.horizontal, T.s4)
                }
                if lots.count > 1 { choice(lots, lot) }
                LotPouch(lot: lot).id(lot.id).transition(.unveil(.top)).padding(.horizontal, T.s4)
            }
            .padding(.bottom, T.s5).animation(Motion.change, value: lot.id).animation(Motion.change, value: trouble)
        }
        .background(T.cobalt.ignoresSafeArea())
        // Le lot montré est celui qui part : le bouton le nomme à VoiceOver, qui ne voit pas la pochette en le lisant.
        .actionFooter {
            Button("Ajouter le lot à WhatsApp") { add(lot) }.buttonStyle(ActStyle(main: true, busy: busy)).disabled(busy)
                .accessibilityLabel("Ajouter le lot \(lot.title) à WhatsApp").accessibilityValue(plural(lot.stickers.count, "sticker", "stickers"))
        }
    }

    private func choice(_ lots: [StickerLot], _ lot: StickerLot) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: T.s2) {
                ForEach(lots) { one in
                    FilterChip(label: one.title, on: one.id == lot.id) { chosen = one.id; trouble = nil }
                        .padding(T.stroke).background { if one.id == lot.id { RoundedRectangle(cornerRadius: T.s5).fill(T.crema) } } // cochée, elle est Cobalt sur Cobalt
                }
            }
            .padding(.horizontal, T.s4)
        }
        .disabled(busy)
    }

    /// WhatsApp refuse un lot de moins de trois. On le dit, et l'image part quand même. Ce qu'il a déjà est là, à côté du grain, posé sur la couture.
    private var few: some View {
        var seen = Set<String>()
        let mine = passport.obtained.filter { seen.insert($0.art).inserted }, one = mine.count < 2
        return leaf(one ? "Encore deux stickers" : "Encore un sticker",
                    "WhatsApp demande au moins trois stickers par lot. " + (one ? "Tu en as un. En attendant, partage-le en image." : "Tu en as deux. En attendant, partage-les en image."),
                    show: mine, send: [first] + mine.filter { $0.art != first.art })
    }
    /// Sans WhatsApp : ni lot, ni famille à choisir. Le sticker d'où l'on vient, et lui seul, part en image.
    private var alone: some View {
        leaf("En image", "WhatsApp n’est pas installé sur cet iPhone\u{00A0}: pas de lot à ajouter. Ton sticker se partage en image.", show: [first], send: [first])
    }
    /// Une feuille Miel et Crema : le titre, ce qu'on a en main sur la couture, la raison, puis un bouton par image qui peut partir.
    private func leaf(_ title: String, _ words: String, show mine: [StickerObtenu], send: [StickerObtenu]) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: T.s5) {
                    PosterFit(title, tone: .miel, cap: 66, lines: 1...2).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 72)
                    held(mine, wide: min(UIScreen.main.bounds.width, 430))
                }
                .padding(.horizontal, T.s4).frame(maxWidth: .infinity)
                .background { T.miel.clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(title))).ignoresSafeArea(edges: .top) }
                VStack(alignment: .leading, spacing: T.s4) {
                    Text(words).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
                    if let trouble { Label(trouble, kit: .alert).font(.subheadline.weight(.semibold)).foregroundStyle(T.tomateText).fixedSize(horizontal: false, vertical: true).transition(.unveil(.top)) }
                    // Un bouton par sticker, celui d'où l'on vient en tête et en Miel. Chacun dit quelle image part.
                    ForEach(send) { s in
                        Button { share(s) } label: { Label("Partager \(s.name) en image", kit: .share) }.buttonStyle(ActStyle(main: s == first, busy: busy && sending == s.id)).disabled(busy)
                            .accessibilityHint("Ouvre la feuille de partage d’iOS")
                    }
                }
                .animation(Motion.change, value: trouble)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, T.s4).padding(.top, 40).padding(.bottom, T.s6)
            }
        }
        .background(T.crema.ignoresSafeArea())
    }
    private func held(_ mine: [StickerObtenu], wide: CGFloat) -> some View {
        let one = mine.count < 2, grain = wide * (one ? 0.52 : 0.36)
        return HStack(alignment: .bottom, spacing: -T.s3) {
            ForEach(mine.prefix(2)) { s in StickerView(art: s.art, id: s.id, side: wide * (one ? 0.36 : 0.26), label: s.name).offset(y: T.s4).zIndex(1) } // il passe la couture
            GrainView(.collection).frame(width: grain, height: grain).padding(.bottom, T.s2).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }

    private func add(_ lot: StickerLot) {
        run {
            switch await WhatsApp.add(lot, from: passport) {
            case .opened: return nil
            case .missing: ready = false; return nil
            case .drawings: return "Un dessin du lot n’a pas pu être chargé. Vérifie ta connexion, puis réessaie."
            case .failed: return "WhatsApp n’a pas reçu le lot. Réessaie, ou partage tes stickers en image."
            }
        }
    }
    private func share(_ one: StickerObtenu) {
        guard !busy else { return }
        sending = one.id
        run {
            guard let png = await StickerImage.png(one, from: passport) else { return "Le dessin n’a pas pu être chargé. Vérifie ta connexion, puis réessaie." }
            guard !Task.isCancelled else { return nil }
            return passport.obtained.contains(one) && StickerSending.open(one, png: png) ? nil : "Le partage ne s’est pas ouvert. Réessaie."
        }
    }
    private func run(_ work: @escaping () async -> String?) {
        guard !busy else { return }
        busy = true; trouble = nil
        Haptic.action()
        job = Task {
            let answer = await work()
            guard !Task.isCancelled else { return }
            trouble = answer; busy = false
            if let trouble { UIAccessibility.post(notification: .announcement, argument: trouble) }
        }
    }
}

/// La pochette : une languette Miel percée pour le crochet, le nom du lot, et les stickers sur leur papier, déchiré en bas.
private struct LotPouch: View {
    let lot: StickerLot
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        VStack(spacing: 0) {
            SideBySide(alignment: .firstTextBaseline) {
                Group { if type.isAccessibilitySize { PosterText(text: lot.title, font: .poster) } else { Text(lot.title.poster) } }.frame(maxWidth: .infinity, alignment: .leading)
                Text("\(lot.stickers.count)").foregroundStyle(T.espresso)
            }
            .font(.poster).minimumScaleFactor(0.6).foregroundStyle(T.cobalt)
            .padding(.horizontal, T.s4).padding(.top, 38).padding(.bottom, T.s4)
            .background { T.miel }
            .overlay(alignment: .top) { hook.padding(.top, T.s3) }
            .accessibilityElement(children: .ignore).accessibilityLabel("Lot \(lot.title), \(lot.stickers.count) stickers").accessibilityAddTraits(.isHeader)
            StickerSheetLayout(calm: type.isAccessibilitySize) {
                ForEach(lot.stickers) { s in
                    StickerView(art: s.art, id: s.id, side: StickerSheetLayout.side(s.id, base: 100), label: s.name).sheetSeed(s.id)
                }
            }
            .padding(.horizontal, T.s2).padding(.top, T.s4).padding(.bottom, T.s6)
            .frame(maxWidth: .infinity).background(T.paperHi)
        }
        .clipShape(TornEdge(.bottom, depth: 10, seed: TornEdge.seed(lot.id)))
    }

    /// Le trou du présentoir : on voit le mur au travers.
    private var hook: some View {
        ZStack { Capsule().frame(width: 84, height: 12); Circle().frame(width: 18, height: 18) }.foregroundStyle(T.cobalt).accessibilityHidden(true)
    }
}

#if DEBUG
/// La pochette seule, avec des dessins publics : `StickerObtenu` ne se fabrique pas, un aperçu passe donc par un faux passeport.
#Preview("Pochette") {
    let names = ["quartiers/centre", "07-outremeuse", "08-hors-chateau", "quartiers/guillemins", "quartiers/belle-ile"]
    let body: [String: Any] = ["signedIn": true, "counts": [String: Any](), "cities": [[String: Any]](), "stickers": names.map { ["id": "quartier:\($0)", "name": $0, "text": "", "family": "quartier", "art": "/brand/stickers/png/\($0).png", "seen": true] as [String: Any] }]
    if let passport = Passport(body), let lot = StickerLot.lots(StickerObtenu.collection(passport, stuck: passport.stickers)).first {
        ScrollView { LotPouch(lot: lot).padding() }.background(T.cobalt)
    }
}
#endif
