import CoreText
import SwiftUI
import UIKit

// Le grain explorateur : ses poses, ses gestes, et ce qu'on écrit à la main à côté de lui.
// Dessins de public/brand/mascots, public/motion et public/brand/motion, tels quels (Assets.xcassets/Ame/Mascotte). Aucune pose ne s'invente ici.
// Il décore : VoiceOver ne le lit pas, et le doigt le traverse. Sa taille vient de l'écran, par `.frame(width:)` : 64 à 144 pt sur le site.

// MARK: Une pose

/// Les 30 poses du kit, et les deux repos que seuls les gestes emploient. Valeur : le nom du fichier.
enum GrainPose: String, CaseIterable, Identifiable {
    case discover, explore, orient, nearby
    case coffeeBreak = "coffee-break"
    case favorite
    case checkIn = "check-in"
    case collection, milestone, empty, waiting, welcome, photo, owner, review, approved, lookout, latte
    case shareGuide = "share-guide"
    case cups, cycling, celebrate, closed, trophy, maintenance, rain, scan, message, grind
    /// Le grain au cadenas (30-private).
    case locked = "private"
    /// Repos de `GrainMove.walk` et de `GrainMove.hatTip`.
    case walk
    case hatTip = "hat-tip"

    var id: String { rawValue }
    var asset: String { "GrainPose-\(rawValue)" }
}

/// Le grain, immobile. `GrainView` et non `Grain` : ce nom est déjà celui du repli de la barre (Shared/CafeGuide.swift).
struct GrainView: View {
    let pose: GrainPose
    /// Le trait est Espresso. Sur Cobalt il se perd : `T.crema`. La pose devient alors d'une seule encre, cœur, cachet et drapeau compris.
    /// Sans effet sur `walk`, dont le corps est peint.
    var ink: Color?

    init(_ pose: GrainPose, ink: Color? = nil) { self.pose = pose; self.ink = ink }

    var body: some View {
        Image(decorative: pose.asset).resizable().inked(pose == .walk ? nil : ink).aspectRatio(1, contentMode: .fit).allowsHitTesting(false)
    }
}

private extension Image {
    func inked(_ ink: Color?) -> some View { renderingMode(ink == nil ? .original : .template).foregroundStyle(ink ?? T.espresso) }
}

// MARK: Un geste

/// Les neuf gestes du kit. Temps, ordre et repos : src/scripts/mascot-manifest.json et page-motion.ts, à changer ensemble.
enum GrainMove: String, CaseIterable, Identifiable {
    case walk, sip
    case hatTip = "hat-tip"
    case stamp, lookout, celebrate, orient, waiting, wave

    var id: String { rawValue }

    /// Millisecondes de chaque image de la bande.
    var timing: [Int] {
        switch self {
        case .walk: [105, 105, 105, 105, 105, 105, 105, 105, 200]
        case .sip: [300, 90, 90, 240, 240, 100, 100, 330, 160]
        case .hatTip: [180, 85, 90, 280, 280, 100, 90, 220]
        case .stamp: [190, 100, 180, 90]
        case .lookout: [130, 95, 160, 90, 90, 90, 160, 90, 170]
        case .celebrate: [180, 75, 75, 95, 75, 75, 180, 100, 90, 95, 90, 220]
        case .orient: [180, 85, 160, 180, 85, 100, 85, 160, 180, 85, 200]
        case .waiting: [160, 80, 85, 80, 150, 160, 80, 85, 80, 180]
        case .wave: [150, 80, 95, 80, 80, 95, 80, 80, 95, 180]
        }
    }

    /// Les images dans l'ordre joué : la marche fait deux cycles de huit, le tampon finit sur l'impact, les autres vont d'un bout à l'autre.
    var sequence: [Int] {
        switch self {
        case .walk: Array(0..<8) + Array(0..<8)
        case .stamp: [0, 1, 2, 3, 2]
        default: Array(timing.indices)
        }
    }

    /// Durée jouée, en secondes : pour caler la suite d'une scène.
    var duration: Double { Double(sequence.reduce(0) { $0 + timing[$1] }) / 1000 }

    /// La pose où le geste commence et finit : la même image que le repos de la bande, en vectoriel (la marche exceptée, son dessin a des masques).
    var rest: GrainPose {
        switch self {
        case .walk: .walk
        case .sip: .coffeeBreak
        case .hatTip: .hatTip
        case .stamp: .checkIn
        case .lookout: .lookout
        case .celebrate: .celebrate
        case .orient: .orient
        case .waiting: .waiting
        case .wave: .welcome
        }
    }

    /// La bande, décodée hors du fil principal : jusqu'à 7 Mo en 3x. On la prend pour jouer, on la rend après.
    fileprivate func strip() async -> UIImage? { await UIImage(named: "GrainBande-\(rawValue)")?.byPreparingForDisplay() }
}

/// Un seul geste à la fois sur l'écran, comme sur le site. Les autres attendent leur tour.
@MainActor private final class GrainStage: ObservableObject {
    static let shared = GrainStage()
    @Published private(set) var holder: UUID?
    func take(_ id: UUID, urgent: Bool) -> Bool {
        guard holder == nil || urgent else { return false }
        holder = id
        return true
    }
    func leave(_ id: UUID) { if holder == id { holder = nil } }
}

/// Le grain fait un geste, une fois, puis se remet au repos (M12). Au repos, il n'y a ni bande en mémoire ni horloge.
/// `playing` passe à vrai : le geste part. Pour le revoir, repasser par faux. Dans une longue page, l'écran le met à vrai quand le grain est visible.
/// « Réduire les animations » : la pose, immobile.
struct GrainPlayer: View {
    let move: GrainMove
    let playing: Bool
    /// Un vrai succès (sticker reçu, visite confirmée) n'attend pas : il prend la place du geste en cours.
    let urgent: Bool
    let ink: Color?

    init(_ move: GrainMove, playing: Bool = true, urgent: Bool = false, ink: Color? = nil) {
        self.move = move
        self.playing = playing
        self.urgent = urgent
        self.ink = ink
    }

    /// Un autre geste est un autre passage : l'ancien s'arrête et rend sa bande, le nouveau part de zéro.
    var body: some View { GrainAct(move: move, playing: playing, urgent: urgent, ink: ink).id(move).transition(.identity) }
}

/// Un passage en scène, pour un geste donné.
private struct GrainAct: View {
    let move: GrainMove
    let playing: Bool
    let urgent: Bool
    let ink: Color?

    @Environment(\.accessibilityReduceMotion) private var still
    @ObservedObject private var stage = GrainStage.shared
    @State private var me = UUID()
    @State private var strip: UIImage?
    @State private var frame = 0
    /// Chaque montée de `playing` est une demande. Honorée, elle ne rejoue pas quand le grain revient à l'écran.
    @State private var request = 0
    @State private var honored: Int?

    init(move: GrainMove, playing: Bool, urgent: Bool, ink: Color?) {
        self.move = move
        self.playing = playing
        self.urgent = urgent
        self.ink = ink
    }

    private var ready: Bool { playing && !still && honored != request && (urgent || stage.holder == nil || stage.holder == me) }

    var body: some View {
        GrainView(move.rest, ink: ink)
            .opacity(strip == nil ? 1 : 0) // elle garde la place : rien ne bouge autour quand la bande la remplace
            .overlay { if let strip { GrainStrip(image: strip, move: move, frame: frame, ink: ink).transition(.identity) } }
            .animation(nil, value: strip == nil) // l'échange est net, même dans un écran qui s'anime
            .onChange(of: playing) { if !$0 { request += 1 } }
            .task(id: ready) { if ready { await play() } } // quitter l'écran, ou perdre son tour, arrête le geste
    }

    @MainActor private func play() async {
        guard stage.take(me, urgent: urgent) else { return }
        let asked = request
        defer { strip = nil; honored = asked; stage.leave(me) }
        guard let image = await move.strip(), !Task.isCancelled else { return }
        frame = move.sequence[0]
        strip = image
        // Chaque image a son échéance depuis le départ : un retard se rattrape, il ne s'ajoute pas.
        let clock = ContinuousClock()
        var due = clock.now
        for n in move.sequence {
            guard stage.holder == me else { return }
            frame = n
            due = due.advanced(by: .milliseconds(move.timing[n]))
            do { try await clock.sleep(until: due, tolerance: .milliseconds(2)) } catch { return }
        }
    }
}

/// Une image de la bande : elle glisse d'une case derrière une fenêtre carrée. Aucun fondu, aucune image entre deux crans.
private struct GrainStrip: View {
    let image: UIImage
    let move: GrainMove
    let frame: Int
    var ink: Color?
    var body: some View {
        GeometryReader { g in
            Image(uiImage: image).resizable().inked(move == .walk ? nil : ink)
                .frame(width: g.size.width * CGFloat(move.timing.count), height: g.size.height)
                .offset(x: -g.size.width * CGFloat(frame))
        }
        .clipped()
        .animation(nil, value: frame)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// La marche au bout du doigt : tirer pour rafraîchir (M21). `travel` : le chemin fait, en points.
/// Une pose tous les 12/256 de sa largeur : décalé d'autant par l'écran, le pied d'appui ne glisse pas. À zéro, il est au repos et rend sa bande.
/// Au lâcher, l'écran anime `travel` : le grain compte ses pas tout le long du trajet, sans sauter.
struct GrainWalk: View, Animatable {
    var travel: CGFloat
    var animatableData: CGFloat { get { travel } set { travel = newValue } }
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var strip: UIImage?

    init(travel: CGFloat) { self.travel = travel }

    var body: some View {
        let moving = travel > 0 && !still
        let walks = moving && strip != nil
        GrainView(.walk)
            .opacity(walks ? 0 : 1)
            .overlay {
                if walks, let strip { GeometryReader { g in GrainStrip(image: strip, move: .walk, frame: Self.pose(travel, side: g.size.width)) }.transition(.identity) }
            }
            .animation(nil, value: walks)
            .task(id: moving) {
                guard moving else { strip = nil; return }
                let image = await GrainMove.walk.strip()
                if !Task.isCancelled { strip = image }
            }
            .onDisappear { strip = nil }
    }

    private static func pose(_ travel: CGFloat, side: CGFloat) -> Int { side > 0 ? Int(travel / (side * 12 / 256)) % 8 : 0 }
}

// MARK: Une note au feutre

/// Quelques mots écrits à la main, à côté de ce qu'ils montrent : « cité par la rédaction », « À bientôt ! ». Au plus une par partie,
/// jamais sur un titre, un visage ou un bouton. L'information existe déjà dans l'écran, VoiceOver ne la relit pas ; sinon, `aloud`.
struct Annotation: View {
    /// Les flèches du kit (public/brand/annotations). En très grand texte, elles laissent la place aux mots.
    enum Arrow: String, CaseIterable { case short, bent, down }

    let text: String
    let arrow: Arrow?
    /// Le côté de la chose montrée. Sans effet sur `down`, qui la montre dessous.
    let toward: HorizontalEdge
    /// Tomate foncé sur Crema. Sur Miel : `T.cobalt`. Sur Cobalt : `T.crema`.
    let ink: Color
    let aloud: Bool

    @Environment(\.dynamicTypeSize) private var size
    @ScaledMetric(relativeTo: .subheadline) private var arrowH: CGFloat = 20

    init(_ text: String, arrow: Arrow? = nil, toward: HorizontalEdge = .leading, ink: Color = Color(hex: DesignTokens.tomateText), aloud: Bool = false) {
        self.text = text
        self.arrow = arrow
        self.toward = toward
        self.ink = ink
        self.aloud = aloud
    }

    var body: some View {
        let shown = size.isAccessibilitySize ? nil : arrow
        VStack(spacing: T.s1) {
            HStack(spacing: T.s1) {
                if let shown, shown != .down, toward == .leading { drawing(shown) }
                Text(text).font(Self.font()).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).rotationEffect(.degrees(-2.5))
                if let shown, shown != .down, toward == .trailing { drawing(shown) }
            }
            if shown == .down { drawing(.down) }
        }
        .foregroundStyle(ink)
        .accessibilityElement(children: .ignore).accessibilityLabel(text).accessibilityHidden(!aloud)
    }

    private func drawing(_ arrow: Arrow) -> some View {
        // Dessinées vers la droite (`short`) et vers la gauche (`bent`) : on retourne celle qui regarde ailleurs.
        let flip = (arrow == .short && toward == .leading) || (arrow == .bent && toward == .trailing)
        return Image(decorative: "NoteArrow-\(arrow.rawValue)").renderingMode(.template).resizable().scaledToFit()
            .frame(height: arrow == .down ? arrowH * 1.4 : arrowH).scaleEffect(x: flip ? -1 : 1, y: 1)
    }

    /// Permanent Marker, pour les notes et la signature du passeport. 15 pt à côté d'une flèche, comme Annotation.astro ; seule en marge, le site (`.hand`) l'écrit de 18 à 22. Elle suit la taille de texte de l'iPhone.
    static func font(_ size: CGFloat = DesignTokens.fsSm, relativeTo style: Font.TextStyle = .subheadline) -> Font { .custom(hand, size: size, relativeTo: style) }

    /// Permanent Marker (Apache 2.0, public/fonts/LICENSES.md), dans le catalogue d'images, inscrite à la première note. À défaut, Marker Felt, comme le site.
    private static let hand: String = {
        let name = "PermanentMarker-Regular"
        if UIFont(name: name, size: 12) == nil, let data = NSDataAsset(name: "PermanentMarker")?.data, let provider = CGDataProvider(data: data as CFData), let font = CGFont(provider) {
            CTFontManagerRegisterGraphicsFont(font, nil)
        }
        return UIFont(name: name, size: 12) == nil ? "MarkerFelt-Thin" : name
    }()
}

// MARK: Galerie

#if DEBUG
/// Toutes les poses, tous les gestes, la marche au doigt et les notes.
struct AmeMascotteDemo: View {
    @State private var playing: GrainMove? = .walk
    @State private var travel = 0.0
    private let columns = [GridItem(.adaptive(minimum: 96), spacing: T.s3)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                part("Gestes") {
                    LazyVGrid(columns: columns, spacing: T.s4) {
                        ForEach(GrainMove.allCases) { move in
                            Button { replay(move) } label: { tile(move.rawValue) { GrainPlayer(move, playing: playing == move, urgent: true) } }.buttonStyle(.plain)
                        }
                    }
                }
                part("Deux arrivées : l’une après l’autre") { HStack { GrainPlayer(.hatTip); GrainPlayer(.wave) }.frame(height: 112) }
                part("Marche au doigt") {
                    GrainWalk(travel: travel).frame(width: 96).offset(x: travel)
                    Slider(value: $travel, in: 0...220).accessibilityLabel("Chemin")
                }
                part("Notes") {
                    Annotation("À bientôt\u{00A0}!")
                    Annotation("cité par la rédaction", arrow: .short)
                    Annotation("juste là", arrow: .bent, toward: .trailing)
                    Annotation("ça commence ici", arrow: .down)
                    HStack(spacing: T.s4) { Annotation("sur Miel", ink: T.cobalt).padding(T.s3).background(T.miel); Annotation("sur Cobalt", ink: T.crema).padding(T.s3).background(T.cobalt) }
                }
                part("Poses") { LazyVGrid(columns: columns, spacing: T.s4) { ForEach(GrainPose.allCases) { pose in tile(pose.rawValue) { GrainView(pose) } } } }
                part("Sur Cobalt") {
                    HStack { GrainView(.checkIn, ink: T.crema); GrainPlayer(.celebrate, ink: T.crema); GrainView(.walk) }.padding(T.s3).background(T.cobalt)
                }
            }
            .padding(T.s4)
        }
        .foregroundStyle(T.cobalt).background(T.crema.ignoresSafeArea())
    }

    /// Le même geste, touché deux fois : il faut repasser par faux.
    private func replay(_ move: GrainMove) {
        playing = nil
        Task { try? await Task.sleep(nanoseconds: 50_000_000); playing = move }
    }
    private func part<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: T.s3) { Text(title.poster).font(.section); content() }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func tile<C: View>(_ name: String, @ViewBuilder _ drawing: () -> C) -> some View {
        VStack(spacing: T.s1) { drawing(); Text(name).font(.footnote) }.contentShape(Rectangle())
    }
}

#Preview { AmeMascotteDemo() }
#endif
