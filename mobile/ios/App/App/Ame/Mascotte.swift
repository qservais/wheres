import CoreText
import SwiftUI
import UIKit

// Le grain explorateur : ses poses, ses gestes, et ce qu'on écrit à la main à côté de lui.
// Dessins de public/brand/mascots, tels quels (Assets.xcassets/Ame/Mascotte), et gestes du moteur du site (`GrainBook`). Aucune pose ne s'invente ici.
// Il décore : VoiceOver ne le lit pas, et le doigt le traverse. Sa taille vient de l'écran, par `.frame(width:)` : 64 à 144 pt sur le site.

// MARK: Une pose

/// Les 30 poses du kit. Valeur : le nom du fichier.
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

    var id: String { rawValue }
    var asset: String { "GrainPose-\(rawValue)" }
}

/// Le grain, immobile. `GrainView` et non `Grain` : ce nom est déjà celui du repli de la barre (Shared/CafeGuide.swift).
struct GrainView: View {
    let pose: GrainPose
    /// Le trait est Espresso. Sur Cobalt il se perd : `T.crema`. La pose devient alors d'une seule encre, cœur, cachet et drapeau compris.
    var ink: Color?

    init(_ pose: GrainPose, ink: Color? = nil) { self.pose = pose; self.ink = ink }

    var body: some View {
        Image(decorative: pose.asset).resizable().inked(ink).aspectRatio(1, contentMode: .fit).allowsHitTesting(false)
    }
}

private extension Image {
    func inked(_ ink: Color?) -> some View { renderingMode(ink == nil ? .original : .template).foregroundStyle(ink ?? T.espresso) }
}

// MARK: Un geste

/// Les onze gestes du grain, redessinés courbe par courbe (`GrainBook`). Valeur : leur nom dans `design/grain/gestes.json`.
enum GrainMove: String, CaseIterable, Identifiable {
    case photo, latte, walk, sip
    case hatTip = "hat-tip"
    case stamp, lookout, celebrate, orient, waiting, wave

    var id: String { rawValue }
    /// Durée jouée, en millisecondes.
    var length: Double { GrainBook.shared?.gestures[rawValue]?.length ?? 0 }

    /// Le dessin d'origine le plus proche, là où le geste n'a pas la place.
    var rest: GrainPose {
        switch self {
        case .photo: .photo
        case .latte: .latte
        case .walk: .explore
        case .sip: .coffeeBreak
        case .hatTip, .wave: .welcome
        case .stamp: .checkIn
        case .lookout: .lookout
        case .celebrate: .celebrate
        case .orient: .orient
        case .waiting: .waiting
        }
    }
    /// Le geste qui anime ce dessin. Le tampon n'en est pas : son encre ne se pose qu'après une visite confirmée.
    init?(playing pose: GrainPose) {
        guard let move = Self.allCases.first(where: { ![.walk, .hatTip, .stamp].contains($0) && $0.rest == pose }) else { return nil }
        self = move
    }
}

/// Une image d'un geste. `paper` : découpée dans son papier Crema, qui suit la silhouette du moment ; pour une photo, un plan ou un aplat.
struct GrainDrawing: View {
    let move: GrainMove
    let ms: Double
    var paper = false
    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height), air = (side * 0.08).rounded(.up) // un bras levé et le papier sortent un peu de la case
            Canvas { c, _ in
                guard let book = GrainBook.shared else { return }
                let k = side / GrainBook.side, one = book.drawing(move.rawValue, at: ms, place: CGAffineTransform(translationX: air, y: air).scaledBy(x: k, y: k))
                if paper {
                    let whole = Path(one.whole), crema = GraphicsContext.Shading.color(Color(hex: book.paper))
                    c.fill(whole, with: crema); c.stroke(whole, with: crema, style: StrokeStyle(lineWidth: book.border * k, lineJoin: .round))
                }
                for (path, ink) in one.shapes { c.fill(Path(path), with: .color(Color(hex: book.inks[ink]))) }
            }
            .frame(width: side + 2 * air, height: side + 2 * air).offset(x: (g.size.width - side) / 2 - air, y: (g.size.height - side) / 2 - air)
        }
        .aspectRatio(1, contentMode: .fit).allowsHitTesting(false).accessibilityHidden(true)
    }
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

/// Le grain fait un geste, une fois, et reste sur sa dernière image (M12). Au repos, aucune horloge ne tourne.
/// `playing` passe à vrai : le geste part. Pour le revoir, repasser par faux. Dans une longue page, l'écran le met à vrai quand le grain est visible.
/// « Réduire les animations » : la dernière image, tout de suite.
struct GrainPlayer: View {
    let move: GrainMove
    let playing: Bool
    /// Un vrai succès (sticker reçu, visite confirmée) n'attend pas : il prend la place du geste en cours.
    let urgent: Bool
    let paper: Bool

    init(_ move: GrainMove, playing: Bool = true, urgent: Bool = false, paper: Bool = false) {
        self.move = move
        self.playing = playing
        self.urgent = urgent
        self.paper = paper
    }

    /// Un autre geste est un autre passage : l'ancien s'arrête, le nouveau part de zéro.
    var body: some View { GrainAct(move: move, playing: playing, urgent: urgent, paper: paper).id(move).transition(.identity) }
}

/// Un passage en scène, pour un geste donné.
private struct GrainAct: View {
    let move: GrainMove
    let playing: Bool
    let urgent: Bool
    let paper: Bool

    @Environment(\.accessibilityReduceMotion) private var still
    @ObservedObject private var stage = GrainStage.shared
    @State private var me = UUID()
    @State private var began: Date?
    /// Chaque montée de `playing` est une demande. Honorée, elle ne rejoue pas quand le grain revient à l'écran.
    @State private var request = 0
    @State private var honored: Int?

    private var ready: Bool { playing && !still && honored != request && (urgent || stage.holder == nil || stage.holder == me) }

    var body: some View {
        Group {
            if let began { TimelineView(.animation) { now in GrainDrawing(move: move, ms: now.date.timeIntervalSince(began) * 1000, paper: paper) } } else { GrainDrawing(move: move, ms: move.length, paper: paper) }
        }
        .transition(.identity).animation(nil, value: began) // l'échange est net, même dans un écran qui s'anime
        .onChange(of: playing) { if !$0 { request += 1 } }
        .task(id: ready) { if ready { await play() } } // quitter l'écran, ou perdre son tour, arrête le geste
    }

    @MainActor private func play() async {
        guard stage.take(me, urgent: urgent) else { return }
        let asked = request
        defer { began = nil; honored = asked; stage.leave(me) }
        began = Date()
        try? await Task.sleep(nanoseconds: UInt64(move.length * 1_000_000))
    }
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
/// Toutes les poses, tous les gestes et les notes.
struct AmeMascotteDemo: View {
    @State private var playing: GrainMove? = .walk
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
                part("Tailles et papier") {
                    HStack(alignment: .bottom) { ForEach([64.0, 96, 144], id: \.self) { GrainPlayer(playing ?? .walk, playing: playing != nil, urgent: true, paper: true).frame(width: $0) } }.padding(T.s3).background(T.cobalt)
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
                    HStack { GrainView(.checkIn, ink: T.crema); GrainPlayer(.celebrate, paper: true) }.padding(T.s3).background(T.cobalt)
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

/// Les onze gestes l'un après l'autre, à 64, 96 et 144 points, avec et sans papier : pour le film de la revue.
struct AmeGestesDemo: View {
    @State private var move = GrainMove.allCases[0]
    @State private var playing = false
    var body: some View {
        VStack(alignment: .leading, spacing: T.s5) {
            Text(move.rawValue.poster).font(.section)
            row(false)
            row(true).background(T.cobalt)
        }
        .padding(T.s4).foregroundStyle(T.cobalt).frame(maxWidth: .infinity, maxHeight: .infinity).background(T.crema.ignoresSafeArea())
        .task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            for one in GrainMove.allCases {
                playing = false; move = one
                try? await Task.sleep(nanoseconds: 300_000_000)
                playing = true
                try? await Task.sleep(nanoseconds: UInt64((one.length + 500) * 1_000_000))
            }
        }
    }
    private func row(_ paper: Bool) -> some View {
        HStack(alignment: .bottom, spacing: T.s2) { ForEach([64.0, 96, 144], id: \.self) { GrainPlayer(move, playing: playing, urgent: true, paper: paper).frame(width: $0) } }.padding(.vertical, T.s4)
    }
}

#Preview { AmeMascotteDemo() }
#endif
