import SwiftUI
import UIKit

// La photo d'un café : comment elle se coupe, s'imprime, s'encadre, et comment elle va de la carte à la fiche.
// Une photo garde ses bords nets. La plupart des photos du guide sont en hauteur : un cadre 4:5 les montre presque entières, un cadre large les ampute.

// MARK: Cadrer

// Le format du cadre et la coupe se calculent dans Design/PhotoShapes.swift, sans interface.

extension Cafe.Photo {
    /// Le point focal du guide, pour un cadre qui coupe. nil : le guide n'en a pas posé ; l'appelant garde alors son repli (le centre, ou `HeroHeight.focus`).
    var point: UnitPoint? { focal.map { UnitPoint(x: $0.x, y: $0.y) } }
}

/// Une image déjà décodée, coupée autour de son point. À découper par celui qui la pose : elle déborde.
private struct FocalImage: View {
    let image: UIImage
    var focus: UnitPoint = .center
    var body: some View {
        GeometryReader { g in
            let r = PhotoCrop.rect(image: image.size, in: g.size, focus: CGPoint(x: focus.x, y: focus.y))
            Image(uiImage: image).resizable().antialiased(true).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
        }
    }
}

// MARK: Encadrer

/// Le bord d'une photo. La distinction se lit à la forme du cadre, pas à une pastille de plus.
enum PhotoFrame: Hashable {
    /// Bord à bord, rien autour : la tête d'une fiche, une vignette.
    case edge
    /// Coupée aux ciseaux, un rien de travers. Trois découpes ; un café garde la sienne (`scissors(for:)`).
    case cut(Int)
    /// Le double filet Cobalt d'une vieille enseigne : une institution.
    case sign

    /// Les formats de la maison (audit des photos du guide, 28/12/2026). `landscape`, la borne large : seulement pour une photo couchée.
    static let portrait = PhotoShapes.portrait, square: CGFloat = 1, landscape = PhotoShapes.widest
    /// Le format de la photo elle-même, borné, s'il est déjà connu ; sinon 4:5. Décidé avant l'image, il ne bouge plus.
    static let own: CGFloat = 0

    static func scissors(for key: String) -> PhotoFrame { .cut(PhotoFrame.seed(key) % Scissors.cuts.count) }
    /// Le cadre d'une carte, d'après la première distinction du café.
    static func card(_ mark: PhotoMark?, key: String) -> PhotoFrame { mark == .institution ? .sign : scissors(for: key) }
    /// Le même calcul que le site pour ses dessins de repli (CafeCard.astro) : stable d'un lancement à l'autre, ce que `hashValue` n'est pas.
    fileprivate static func seed(_ key: String) -> Int { key.utf16.reduce(0) { $0 + Int($1) } }
    fileprivate var blade: Int? { if case .cut(let n) = self { return n } else { return nil } }
    /// Le papier entre le bord du cadre et la photo : l'enseigne a ses filets.
    fileprivate var margin: CGFloat { self == .sign ? 9 : 0 }
}

/// Un rectangle coupé aux ciseaux : des bords droits, jamais tout à fait d'équerre. `depth` à 0 : un vrai rectangle (la photo s'ouvre en vol).
struct Scissors: Shape {
    var cut: Int
    var depth: CGFloat = 1
    var animatableData: CGFloat { get { depth } set { depth = newValue } }

    /// Les trois découpes du catalogue, en parts du cadre : la même coupe sur une vignette et sur une couverture.
    fileprivate static let cuts: [[CGPoint]] = [
        [CGPoint(x: 0, y: 0.011), CGPoint(x: 0.986, y: 0), CGPoint(x: 1, y: 0.989), CGPoint(x: 0.012, y: 1)],
        [CGPoint(x: 0.013, y: 0), CGPoint(x: 1, y: 0.014), CGPoint(x: 0.988, y: 1), CGPoint(x: 0, y: 0.986)],
        [CGPoint(x: 0, y: 0), CGPoint(x: 0.99, y: 0.012), CGPoint(x: 1, y: 0.992), CGPoint(x: 0.52, y: 1), CGPoint(x: 0.008, y: 0.984)],
    ]
    func path(in rect: CGRect) -> Path {
        let corners = Self.cuts[abs(cut) % Self.cuts.count].map { CGPoint(x: rect.minX + rect.width * at($0.x), y: rect.minY + rect.height * at($0.y)) }
        return Path { p in p.addLines(corners); p.closeSubpath() }
    }
    /// Un coin, entre l'équerre et sa coupe.
    private func at(_ v: CGFloat) -> CGFloat {
        let square: CGFloat = v < 0.1 ? 0 : v > 0.9 ? 1 : v
        return square + (v - square) * depth
    }
}

/// Sous le doigt (`CardPress`) : une photo coupée descend sur son ombre, comme le bouton principal sur sa semelle. Faux partout ailleurs.
private struct PhotoPressedKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var photoPressed: Bool { get { self[PhotoPressedKey.self] } set { self[PhotoPressedKey.self] = newValue } }
}

private struct Framed: ViewModifier {
    let frame: PhotoFrame
    @Environment(\.photoPressed) private var pressed
    /// L'ombre fait 3 pt : appuyée, la photo en garde 1. Sa place ne change pas, rien autour ne bouge.
    private static let sink: CGFloat = 2
    func body(content: Content) -> some View {
        switch frame {
        case .edge: content.clipShape(Rectangle())
        case .cut(let n):
            content.clipShape(Scissors(cut: n)).offset(y: pressed ? Self.sink : 0)
                .background { Scissors(cut: n).fill(T.espresso.opacity(0.18)).offset(y: 3) } // l'ombre du site, à plat
                .animation(Motion.touch, value: pressed)
        case .sign:
            content.clipShape(Rectangle()).padding(frame.margin).background(T.crema)
                .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 3) }
                .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke).padding(6) }
        }
    }
}

/// Les distinctions publiques d'un café (`badges` de la liste, `distinctions[].kind` de la fiche). Mots et ordre du site : src/domain/cafe-badges.ts.
enum PhotoMark: String, CaseIterable {
    case new, institution, popular
    var label: String { switch self { case .new: "Nouveau\u{00A0}!"; case .institution: "Institution"; case .popular: "Chouchou du coin" } }
    /// Une carte ne montre que la première. Une distinction inconnue de cette version ne dit rien.
    static func first(of codes: [String]?) -> PhotoMark? { let held = codes ?? []; return allCases.first { held.contains($0.rawValue) } }
}

/// L'étiquette qui mord le bord de la photo : Miel à dents, plaque Cobalt, ou papier Praline coupé.
struct PhotoTag: View {
    let mark: PhotoMark
    var body: some View {
        Text(mark.label.poster).font(.bar).foregroundStyle(ink)
            .lineLimit(mark == .popular ? 2 : 1).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
            .padding(.horizontal, T.s3).padding(.vertical, 6)
            .background { ground }
            .rotationEffect(.degrees(mark == .institution ? 0 : -3))
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // au-delà, elle couvrirait la photo ; la carte dit le mot à VoiceOver
            .accessibilityLabel(mark.label) // les capitales de l'affiche peuvent s'épeler
    }
    /// Un petit texte : Cobalt sur Miel, mais Espresso sur Praline, où le Cobalt ne se lit pas assez (4,23:1).
    private var ink: Color { switch mark { case .new: T.cobalt; case .institution: T.crema; case .popular: T.espresso } }
    @ViewBuilder private var ground: some View {
        switch mark {
        case .new: Teeth().fill(T.miel)
        case .institution: Rectangle().fill(T.cobalt).overlay { Rectangle().strokeBorder(T.crema, lineWidth: 1).padding(3) }
        case .popular: Scissors(cut: 1, depth: 3).fill(Color(hex: DesignTokens.praline))
        }
    }
}

/// Un papier dont les deux petits côtés sont dentelés, comme un ruban coupé.
private struct Teeth: Shape {
    func path(in rect: CGRect) -> Path {
        let n = max(2, Int((rect.height / 7).rounded())), step = rect.height / CGFloat(n), deep: CGFloat = 4
        return Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            for i in 0..<n { // descend à droite, puis remonte à gauche
                let y = rect.minY + CGFloat(i) * step
                p.addLine(to: CGPoint(x: rect.maxX - deep, y: y + step / 2)); p.addLine(to: CGPoint(x: rect.maxX, y: y + step))
            }
            p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            for i in 0..<n {
                let y = rect.maxY - CGFloat(i) * step
                p.addLine(to: CGPoint(x: rect.minX + deep, y: y - step / 2)); p.addLine(to: CGPoint(x: rect.minX, y: y - step))
            }
            p.closeSubpath()
        }
    }
}

extension View {
    /// Pose l'étiquette à cheval sur le bord. Rien sans distinction, et rien tant que la photo n'est pas là (`PhotoArrived`) : sur une case encore
    /// vide, « Nouveau ! » étiquetait du papier.
    func photoTag(_ mark: PhotoMark?, alignment: Alignment = .topLeading) -> some View {
        overlayPreferenceValue(PhotoArrived.self, alignment: alignment) { there in
            if let mark, there { PhotoTag(mark: mark).padding(.horizontal, T.s2).offset(y: alignment.vertical == .bottom ? 10 : -10) }
        }
    }
}
/// La photo d'une carte est à l'écran, ou son dessin de repli. Dit par `PrintedPhoto`, lu par `photoTag`.
struct PhotoArrived: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

// MARK: Imprimer

/// Une photo qui s'imprime (M11) : du papier rayé, puis l'image monte du bas, bord net, une seule fois. Déjà en mémoire, elle est là tout de suite.
/// Elle ne se charge pas : le grain du kit la remplace. Chargement et mémoire : ceux de RemoteImage.
struct PrintedPhoto: View {
    /// Les tailles de la même photo : la voulue d'abord, puis celles qui la remplacent.
    let urls: [URL]
    /// Le slug du café : il choisit le dessin de repli, toujours le même.
    let key: String
    let focus: UnitPoint
    /// nil : la photo prend la place qu'on lui donne.
    let ratio: CGFloat?
    let framing: PhotoFrame
    /// Une photo que l'appelant charge lui-même (celles du journal sont privées). `urls` est alors vide.
    private let handed: Handed?
    private struct Handed: Equatable { let image: UIImage? }
    fileprivate var tape: Tape?
    /// Sans photo, la tasse couronnée : la page a déjà son grain, un deuxième ferait double.
    var cup = false
    private var hushed = false

    @Environment(\.accessibilityReduceMotion) private var still
    @State private var image: UIImage?
    @State private var shown: Double
    /// L'image couvre tout : le papier rayé n'a plus à être dessiné.
    @State private var dry: Bool
    @State private var missing = false
    /// Le cadre d'une photo donnée, choisi à la création : arrivée après, l'image ne le change pas.
    @State private var held: CGFloat

    /// `ratio` : `.own` par défaut, `PhotoFrame.portrait` pour une grille régulière.
    init(urls: [URL], key: String = "", focus: UnitPoint = .center, ratio: CGFloat? = PhotoFrame.own, framing: PhotoFrame = .edge) {
        self.init(urls: urls, handed: nil, key: key, focus: focus, ratio: ratio == PhotoFrame.own ? PhotoShapes.frame(for: urls.first) : ratio, framing: framing)
    }
    /// Une image déjà lue. nil : elle arrive, le papier l'attend ; elle s'imprimera. L'appelant retire la vue si elle ne vient pas.
    init(image: UIImage?, focus: UnitPoint = .center, ratio: CGFloat? = PhotoFrame.own, framing: PhotoFrame = .edge) {
        self.init(urls: [], handed: Handed(image: image), key: "", focus: focus, ratio: ratio, framing: framing)
    }
    private init(urls: [URL], handed: Handed?, key: String, focus: UnitPoint, ratio: CGFloat?, framing: PhotoFrame) {
        self.urls = urls; self.handed = handed; self.key = key; self.focus = focus; self.ratio = ratio; self.framing = framing
        let known = handed?.image ?? RemoteImage.known(urls)
        _held = State(initialValue: PhotoShapes.frame(known.map { $0.size.width / $0.size.height }))
        _image = State(initialValue: known)
        _shown = State(initialValue: known == nil ? 0 : 1)
        _dry = State(initialValue: known != nil)
    }
    /// La photo d'un café de la liste. `width` : 320, 480, 640 ou 1080, les largeurs que le site fabrique.
    /// `focus` nil : le point focal que le guide a posé sur cette photo, le même dans tous les cadres ; sans lui, le centre.
    init(_ photo: Cafe.Photo?, key: String, width: Int = 640, focus: UnitPoint? = nil, ratio: CGFloat? = PhotoFrame.own, framing: PhotoFrame = .edge) {
        let sizes = photo?.sizes(width)
        self.init(urls: [sizes?.url].compactMap { $0 } + (sizes?.others ?? []), key: key, focus: focus ?? photo?.point ?? .center, ratio: ratio, framing: framing)
    }

    /// Un tirage : bord de papier, ombre à plat, un bout de scotch. Un seul par vue. L'aspect donné est celui de la photo, le bord s'ajoute autour.
    /// `when` : faux, sa place reste vide ; il se pose quand il devient vrai. Déjà vrai à l'ouverture, il est posé.
    func taped(_ tilt: Double = 5, when: Bool = true) -> PrintedPhoto { var copy = self; copy.tape = Tape(tilt: tilt, when: when); return copy }

    /// Sans impression : une photo qu'on amène du doigt est là tout de suite, elle ne se déroule pas en glissant.
    func quiet(_ on: Bool = true) -> PrintedPhoto { var copy = self; copy.hushed = on; return copy }

    func withCup() -> PrintedPhoto { var copy = self; copy.cup = true; return copy }

    var body: some View {
        sheet.task(id: Wanted(urls: urls, handed: handed)) { await load() }.task(id: Wanted(urls: urls, handed: handed)) { await tire() }.accessibilityHidden(true)
            .preference(key: PhotoArrived.self, value: image != nil || missing || urls.isEmpty && handed == nil)
    }
    /// Sans réseau, ou quand le service se tait, la lecture peut attendre une minute avant d'échouer : la photo restait un grand aplat de papier.
    /// Passé ce délai, le dessin de la maison prend sa place ; la lecture continue, et l'image s'imprime par-dessus si elle finit par venir.
    private func tire() async {
        guard handed == nil, !urls.isEmpty, image == nil else { return }
        do { try await Task.sleep(nanoseconds: AppRouter.shared.dock.online ? 4_000_000_000 : 600_000_000) } catch { return } // hors ligne, le temps de relire le disque
        if image == nil { missing = true }
    }
    private struct Wanted: Equatable { let urls: [URL], handed: Handed? }

    @ViewBuilder private var sheet: some View { if let tape { photo.modifier(Taped(tape: tape)) } else { photo } }
    private var photo: some View { plate.overlay { picture.modifier(Framed(frame: framing)) } }

    private var shape: CGFloat? { ratio == PhotoFrame.own ? held : ratio }
    @ViewBuilder private var plate: some View { if let ratio = shape { Color.clear.aspectRatio(ratio, contentMode: .fit) } else { Color.clear } }

    @ViewBuilder private var picture: some View {
        if missing || urls.isEmpty && handed == nil {
            Group { if cup { Color.clear.overlay { Image(decorative: "RepliTasse").resizable().scaledToFill() }.clipped() } else { PhotoFallback(key: key) } }.transition(.identity)
        } else {
            ZStack {
                if !dry { T.paperLo; Hatch().stroke(T.cobalt.opacity(0.07), lineWidth: 1) }
                // Le masque est posé avant l'image : arrivée avec lui, elle n'aurait pas de départ d'où monter.
                Color.clear.overlay { if let image { FocalImage(image: image, focus: focus).transition(.identity) } }.modifier(Unveil(p: shown))
            }
            .transition(.identity)
        }
    }

    private func load() async {
        if let handed {
            if let given = handed.image { await show(given) }
            return
        }
        for url in urls {
            if let loaded = await RemoteImage.load(url) {
                if !Task.isCancelled { await show(loaded) }
                return
            }
            if Task.isCancelled { return }
        }
        if image == nil { missing = !urls.isEmpty } // l'ancienne taille reste plutôt qu'un dessin
    }
    private func show(_ arrived: UIImage) async {
        image = arrived; missing = false
        if shown == 0 { withAnimation(still || hushed || LaunchIntro.shared.isUp ? nil : Motion.print) { shown = 1 } } // une vignette devenue grande photo ne se réimprime pas
        if !dry {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if !Task.isCancelled { dry = true } // interrompue en pleine impression, elle garde son papier : la lecture suivante l'ôtera
        }
    }
}

// MARK: Scotcher

private struct Tape: Equatable { var tilt: Double, when: Bool; static let border: CGFloat = 5 }

/// Le tirage posé sur une page. Il pivote sous son scotch en se posant (M9), comme les titres scotchés.
private struct Taped: ViewModifier {
    let tape: Tape
    /// 0 : pas encore là. 1 : posé.
    @State private var laid: Double
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type

    init(tape: Tape) { self.tape = tape; _laid = State(initialValue: tape.when ? 1 : 0) }

    func body(content: Content) -> some View {
        let tilt = type.isAccessibilitySize ? 0 : tape.tilt // très grand texte : rien de penché
        paper(content).modifier(Laying(p: laid, part: .paper))
            .overlay { strip(1 - 1.5 * tilt) }
            .rotationEffect(.degrees(tilt))
            .onChange(of: tape.when) { on in
                if on { withAnimation(still ? nil : Motion.scene(0.78)) { laid = 1 } } else { laid = 0 }
            }
    }
    private func paper(_ content: Content) -> some View {
        content.padding(Tape.border).background(T.paperHi).background { Rectangle().fill(T.espresso.opacity(0.28)).offset(x: 2, y: 3) }
    }
    private func strip(_ lean: Double) -> some View {
        GeometryReader { g in
            TapeStrip().frame(width: min(g.size.width * 0.51, 64), height: 16)
                .modifier(Laying(p: laid, part: .tape))
                .rotationEffect(.degrees(lean)).offset(y: -9).frame(width: g.size.width)
        }
    }
}

/// Le ruban des titres scotchés (Papier.swift), à la taille d'un tirage.
private struct TapeStrip: View {
    var body: some View {
        Color(hex: 0xFADE9A)
            .overlay { Ends().stroke(T.cobalt.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 2])) }
    }
    private struct Ends: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in for x in [r.minX + 0.5, r.maxX - 0.5] { p.move(to: CGPoint(x: x, y: r.minY)); p.addLine(to: CGPoint(x: x, y: r.maxY)) } }
        }
    }
}

/// `sl-land` et `sl-tape` du site, comme `TapedTitle` : le papier tombe et se balance, le scotch claque quand il touche. À 0, rien.
private struct Laying: ViewModifier, Animatable {
    enum Part { case paper, tape }
    var p: Double
    let part: Part
    var animatableData: Double { get { p } set { p = newValue } }

    private static let swing = Keys([(0, -7, .contact), (0.26, 0, .out), (0.42, 2.6, .inOut), (0.6, -1.4, .inOut), (0.78, 0.7, .inOut), (0.9, -0.3, .inOut), (1, 0, .inOut)])
    private static let drop = Keys([(0, -14, .contact), (0.26, 0, .out), (1, 0, .out)])

    func body(content: Content) -> some View {
        let paper = part == .paper, stuck = paper ? 1 : span(p, 0.2 / 0.78, 0.36 / 0.78)
        content
            .scaleEffect(CGFloat(1.5 - 0.5 * Ease.contact(stuck)))
            .opacity(p > 0 && stuck > 0 ? 1 : 0)
            .rotationEffect(.degrees(paper ? Self.swing(p) : 0), anchor: .top)
            .offset(y: paper ? CGFloat(Self.drop(p)) : 0)
    }
}

/// Les filets à 135° du site (img-load.css) : tous les 12 points, comptés en travers des traits.
private struct Hatch: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            for x in stride(from: rect.minX - rect.height, to: rect.maxX, by: 17) { // 12 × √2
                p.move(to: CGPoint(x: x, y: rect.maxY)); p.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            }
        }
    }
}

/// Pas de photo : les deux dessins de public/brand/fallback, recomposés avec les poses du kit pour tenir dans tout format, en hauteur aussi.
struct PhotoFallback: View {
    var key = ""
    var body: some View {
        let odd = PhotoFrame.seed(key) % 2 == 1
        GeometryReader { g in
            let disc = min(g.size.width * 0.68, g.size.height * 0.76), top = (g.size.height - disc) / 2
            ZStack(alignment: .top) {
                odd ? Color(hex: DesignTokens.praline) : T.crema
                Path { p in // le comptoir : trois filets, au pied du grain
                    for i in 0..<3 { let y = top + disc * (0.957 + 0.1 * CGFloat(i)); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y)) }
                }
                .stroke(T.cobalt.opacity(0.28), lineWidth: 1)
                Circle().fill(odd ? T.crema : T.miel).overlay { GrainView(odd ? .coffeeBreak : .lookout).frame(width: disc * 0.957).offset(y: disc * -0.036) } // 134 pour un rond de 140, les pieds au comptoir
                    .frame(width: disc, height: disc).offset(y: top)
            }
        }
        .clipped().accessibilityHidden(true)
    }
}

// MARK: De la carte à la fiche

// iOS 18 et après : le zoom du système, geste de retour compris (PhotoSource et PhotoZoom, ShellView). Avant, la pile n'a pas de transition à soi :
// l'écran change pour de vrai, tout de suite, et seule son image voyage par-dessus (M1, M2).
//
// Pose : `.photoFlights()` sur la NavigationStack ; `.photoSource(…)` sur la photo d'une carte ; `.photoLanding(…)` sur la tête de la fiche.
// Départ : `flight.open(route) { path.append(…) }` depuis un Button (un NavigationLink pousse sans prévenir) ; `flight.back(route) { path.removeLast() }`
// depuis le bouton retour. `flight` : `@Environment(\.photoFlight)`. Le bord gauche garde le geste du système. Un café, une seule source par écran.

extension EnvironmentValues {
    @Entry var photoFlight: PhotoFlight?
}

@MainActor final class PhotoFlight: ObservableObject {
    /// Une photo posée quelque part : sa place à l'écran, son point, sa découpe.
    fileprivate struct Spot { var rect: CGRect, focus: UnitPoint, cut: Int? }
    fileprivate struct Trip {
        let id = UUID(), route: CafeRoute, opening: Bool, image: UIImage
        /// L'écran qu'on quitte, tel qu'il était.
        let scene: UIView
        let from: Spot
        var to: Spot?
        /// Pas d'arrivée à l'écran : l'ancien écran s'efface quand même au bord net, sa photo avec lui.
        var lost = false
    }
    @Published fileprivate var trip: Trip?
    @Published fileprivate var share = 0.0
    fileprivate weak var host: UIView?
    private struct Held { weak var view: PhotoProbe? }
    private var sources: [CafeRoute: Held] = [:], landings: [CafeRoute: Held] = [:]
    private var end: Task<Void, Never>?

    /// Avant iOS 18 seulement. `-WCVol YES` (debug) : le voir sur un simulateur récent.
    fileprivate static let flies: Bool = {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "WCVol") { return true }
        #endif
        if #available(iOS 18.0, *) { return false } else { return true }
    }()

    /// M1. `push` change la pile et rien d'autre ; il est toujours appelé, une fois, tout de suite.
    func open(_ route: CafeRoute, push: () -> Void) { travel(route, opening: true, push) }
    /// M2. La carte n'est plus à l'écran, ou ce n'est pas sa photo qu'on quitte : le retour du système.
    func back(_ route: CafeRoute, pop: () -> Void) { travel(route, opening: false, pop) }
    /// Un toucher pendant le vol le termine : tout est déjà à sa place dessous.
    func finish() { end?.cancel(); end = nil; if trip != nil { trip = nil }; if share != 0 { share = 0 } }

    private func travel(_ route: CafeRoute, opening: Bool, _ go: () -> Void) {
        finish()
        guard Self.flies, !UIAccessibility.isReduceMotionEnabled, !UIAccessibility.isVoiceOverRunning, let host, let window = host.window,
              let probe = held(route, landing: !opening), probe.ready, let image = RemoteImage.known(probe.urls), let from = spot(probe),
              opening || sources[route]?.view != nil, // la carte a quitté la liste : pas de vol vers le vide
              let scene = window.snapshotView(afterScreenUpdates: false) else { go(); return }
        trip = Trip(route: route, opening: opening, image: image, scene: scene, from: from)
        var plain = Transaction(animation: nil)
        plain.disablesAnimations = true
        withTransaction(plain, go)
        later(0.3) { $0.slip() } // l'arrivée ne se montre pas : on n'attend pas plus
    }

    fileprivate func hides(_ route: CafeRoute, landing: Bool) -> Bool { trip.map { !$0.lost && $0.route == route && $0.opening == landing } ?? false }

    /// Une photo entre à l'écran, ou change de taille.
    fileprivate func joined(_ probe: PhotoProbe) {
        guard let route = probe.route else { return }
        if probe.landing { landings[route] = Held(view: probe) } else { sources[route] = Held(view: probe) }
        guard let trip, trip.to == nil, !trip.lost, trip.route == route, trip.opening == probe.landing else { return }
        Task { [weak self, weak probe] in
            try? await Task.sleep(nanoseconds: 16_000_000) // une image : la mise en page se finit, le défilement retrouve sa place
            guard let self, let probe, let now = self.trip, now.id == trip.id, now.to == nil, !now.lost else { return }
            guard !probe.bounds.isEmpty else { return } // pas encore mise en page : `layoutSubviews` rappelle, le délai veille
            guard let to = self.spot(probe) else { self.slip(); return }
            self.trip?.to = to
            self.play()
        }
    }

    private func slip() { trip?.lost = true; play() }
    private func play() {
        withAnimation(Motion.morph) { share = 1 }
        later(0.5) { $0.finish() } // le ressort est à moins d'un point de l'arrivée
    }
    private func later(_ seconds: Double, then act: @escaping @MainActor (PhotoFlight) -> Void) {
        end?.cancel()
        end = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            if !Task.isCancelled, let self { act(self) }
        }
    }

    private func held(_ route: CafeRoute, landing: Bool) -> PhotoProbe? {
        let view = (landing ? landings : sources)[route]?.view
        return view?.route == route && view?.window != nil ? view : nil // une cellule recyclée montre un autre café
    }
    /// nil : hors de l'écran, ou à peine dedans.
    private func spot(_ probe: PhotoProbe) -> Spot? {
        guard let host, probe.window != nil else { return nil }
        let inner = probe.bounds.insetBy(dx: probe.margin, dy: probe.margin)
        guard !inner.isEmpty else { return nil }
        let rect = probe.convert(inner, to: host), seen = rect.intersection(host.bounds)
        guard !seen.isNull, seen.height > rect.height / 3, seen.width > rect.width / 3 else { return nil }
        return Spot(rect: rect, focus: probe.focus, cut: probe.blade)
    }
}

/// Un repère invisible derrière une photo. Sa place se lit au moment du vol : rien ne se mesure pendant le défilement.
private final class PhotoProbe: UIView {
    var route: CafeRoute?
    var landing = false, ready = true
    var urls: [URL] = []
    var focus = UnitPoint.center
    var blade: Int? // pas `cut` : UIResponder a déjà `cut(_:)`
    var margin: CGFloat = 0
    weak var flight: PhotoFlight?
    override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { flight?.joined(self) } }
    override func layoutSubviews() { super.layoutSubviews(); if window != nil { flight?.joined(self) } }
}

private struct ProbeView: UIViewRepresentable {
    let flight: PhotoFlight, route: CafeRoute, landing: Bool, urls: [URL], focus: UnitPoint, framing: PhotoFrame, ready: Bool, border: CGFloat
    func makeUIView(context: Context) -> PhotoProbe { let view = PhotoProbe(); view.isUserInteractionEnabled = false; view.backgroundColor = .clear; return view }
    func updateUIView(_ view: PhotoProbe, context: Context) {
        view.flight = flight; view.landing = landing; view.urls = urls; view.focus = focus; view.blade = framing.blade; view.margin = framing.margin + border; view.ready = ready
        if view.route != route { view.route = route; view.setNeedsLayout() }
    }
}

private struct PhotoSpot: ViewModifier {
    let route: CafeRoute?, landing: Bool, urls: [URL], focus: UnitPoint, framing: PhotoFrame, ready: Bool
    var border: CGFloat = 0 // le papier d'un tirage : la photo part de son bord à elle
    @Environment(\.photoFlight) private var flight
    func body(content: Content) -> some View {
        if PhotoFlight.flies, let flight, let route {
            content.modifier(Leaving(flight: flight, route: route, landing: landing))
                .background { ProbeView(flight: flight, route: route, landing: landing, urls: urls, focus: focus, framing: framing, ready: ready, border: border) }
        } else { content }
    }
}
/// À l'arrivée, la place reste vide tant que la photo vole.
private struct Leaving: ViewModifier {
    @ObservedObject var flight: PhotoFlight
    let route: CafeRoute, landing: Bool
    func body(content: Content) -> some View {
        let away = flight.hides(route, landing: landing)
        content.opacity(away ? 0 : 1).animation(nil, value: away) // le ressort du vol ne doit pas en faire un fondu
    }
}

extension View {
    /// La photo d'une carte, d'où part le vol. `route` nil : elle ne vole pas.
    func photoSource(_ route: CafeRoute?, urls: [URL], focus: UnitPoint = .center, framing: PhotoFrame = .edge) -> some View {
        modifier(PhotoSource(id: route)).modifier(PhotoSpot(route: route, landing: false, urls: urls, focus: focus, framing: framing, ready: true))
    }
    /// La photo en tête de la fiche. `ready` faux : ce n'est pas celle de la carte (galerie à la troisième photo), le retour est celui du système.
    func photoLanding(_ route: CafeRoute?, urls: [URL], focus: UnitPoint = .center, framing: PhotoFrame = .edge, ready: Bool = true) -> some View {
        modifier(PhotoSpot(route: route, landing: true, urls: urls, focus: focus, framing: framing, ready: ready))
    }
    /// L'étage où volent les photos : sur la pile d'un onglet, une fois.
    func photoFlights() -> some View { modifier(FlightDeck()) }
}
extension PrintedPhoto {
    /// `photoSource`, avec l'adresse, le point, la découpe et le bord de cette photo.
    func source(of route: CafeRoute?) -> some View { modifier(PhotoSource(id: route)).modifier(spot(route, landing: false)) }
    func landing(for route: CafeRoute?, ready: Bool = true) -> some View { modifier(spot(route, landing: true, ready: ready)) }
    private func spot(_ route: CafeRoute?, landing: Bool, ready: Bool = true) -> PhotoSpot {
        PhotoSpot(route: route, landing: landing, urls: urls, focus: focus, framing: framing, ready: ready, border: tape == nil ? 0 : Tape.border)
    }
}

private struct FlightDeck: ViewModifier {
    @StateObject private var flight = PhotoFlight()
    func body(content: Content) -> some View {
        content.environment(\.photoFlight, flight)
            .overlay { if PhotoFlight.flies { FlightLayer(flight: flight).ignoresSafeArea() } }
    }
}

private struct FlightLayer: View {
    @ObservedObject var flight: PhotoFlight
    var body: some View {
        ZStack {
            Deck(flight: flight)
            if let trip = flight.trip {
                Flying(trip: trip, share: flight.share).id(trip.id).contentShape(Rectangle()).onTapGesture { flight.finish() }.transition(.identity)
            }
        }
        .allowsHitTesting(flight.trip != nil).accessibilityHidden(true)
    }
}
/// Le repère de l'écran entier : les places s'y mesurent.
private struct Deck: UIViewRepresentable {
    let flight: PhotoFlight
    func makeUIView(context: Context) -> UIView { let view = UIView(); view.isUserInteractionEnabled = false; view.backgroundColor = .clear; flight.host = view; return view }
    func updateUIView(_ view: UIView, context: Context) { flight.host = view }
}

/// Un seul nombre mène la scène. À l'aller, l'ancien écran s'efface du bas vers le haut : la fiche monte. Au retour, la fiche redescend.
/// Le cadre se recalcule à chaque image : la photo n'est jamais étirée, son point ne bouge pas.
private struct Flying: View, Animatable {
    let trip: PhotoFlight.Trip
    var share: Double
    var animatableData: Double { get { share } set { share = newValue } }

    var body: some View {
        let to = trip.to ?? trip.from, s = CGFloat(share), a = trip.from.rect, b = to.rect
        let x = mix(a.minX, b.minX), y = mix(a.minY, b.minY), width = max(0, mix(a.width, b.width)), height = max(0, mix(a.height, b.height))
        let focus = UnitPoint(x: mix(trip.from.focus.x, to.focus.x), y: mix(trip.from.focus.y, to.focus.y))
        let depth = mix(trip.from.cut == nil ? 0 : 1, to.cut == nil ? 0 : 1)
        ZStack(alignment: .topLeading) {
            LeftScreen(view: trip.scene)
                .overlay(alignment: .topLeading) { if !trip.lost { T.crema.frame(width: a.width, height: a.height).offset(x: a.minX, y: a.minY) } } // la photo a quitté sa place
                .clipShape(Strip(top: trip.opening ? 0 : s, bottom: trip.opening ? 1 - s : 1))
            if !trip.lost {
                FocalImage(image: trip.image, focus: focus)
                    .frame(width: width, height: height)
                    .clipShape(Scissors(cut: trip.from.cut ?? to.cut ?? 0, depth: depth))
                    .offset(x: x, y: y)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Du départ à l'arrivée, à cet instant.
    private func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat { from + (to - from) * CGFloat(share) }

    private struct LeftScreen: UIViewRepresentable {
        let view: UIView
        func makeUIView(context: Context) -> UIView { view.isUserInteractionEnabled = false; return view }
        func updateUIView(_ view: UIView, context: Context) {}
    }
    /// Une bande de l'écran, en parts de sa hauteur.
    private struct Strip: Shape {
        let top: CGFloat, bottom: CGFloat
        func path(in rect: CGRect) -> Path { Path(CGRect(x: rect.minX, y: rect.minY + rect.height * top, width: rect.width, height: max(0, rect.height * (bottom - top)))) }
    }
}

#if DEBUG
// MARK: Démonstration

/// Les photos du guide sous toutes leurs formes, et le vol d'une carte à une fiche. `-WCVol YES` : le vol d'avant iOS 18.
struct AmePhotoDemo: View {
    @State private var cafes: [Cafe] = []
    @State private var path: [CafeRoute] = []
    @State private var round = 0
    @State private var posed = false
    @Namespace private var space

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: T.s5) {
                    Button("Réimprimer") { round += 1 }.buttonStyle(ActStyle())
                    part("Le vol : touche une carte") {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: T.s4), GridItem(.flexible())], spacing: T.s5) {
                            ForEach(Array(cafes.prefix(6).enumerated()), id: \.element.id) { i, cafe in FlightCard(cafe: cafe, mark: i < 3 ? PhotoMark.allCases[i] : nil, path: $path) }
                        }
                    }
                    if let cafe = cafes.first(where: { $0.slug == "grain-liege" }) ?? cafes.first {
                        part("Le même sujet, au centre puis à 85 %") {
                            PrintedPhoto(cafe.photo, key: cafe.slug, focus: .center, ratio: PhotoFrame.landscape)
                            PrintedPhoto(cafe.photo, key: cafe.slug, focus: UnitPoint(x: 0.5, y: 0.85), ratio: PhotoFrame.landscape)
                        }
                        part("4:5, 1:1, 1,34") {
                            HStack(alignment: .top, spacing: T.s2) { ForEach([PhotoFrame.portrait, PhotoFrame.square, PhotoFrame.landscape], id: \.self) { PrintedPhoto(cafe.photo, key: cafe.slug, ratio: $0) } }
                        }
                    }
                    part("Les trois découpes, l'enseigne") {
                        HStack(spacing: T.s3) { ForEach([PhotoFrame.cut(0), .cut(1), .cut(2), .sign], id: \.self) { PrintedPhoto(cafes.last?.photo, key: "demo", framing: $0) } }
                    }
                    part("Le format de chaque photo") {
                        HStack(alignment: .top, spacing: T.s3) { ForEach(cafes.prefix(4), id: \.id) { PrintedPhoto($0.photo, key: $0.slug) } }
                    }
                    part("Le tirage : posé, puis une photo donnée") {
                        HStack(spacing: T.s5) {
                            PrintedPhoto(cafes.first?.photo, key: "demo", width: 320, ratio: nil).taped(5).frame(width: 86, height: 108)
                            PrintedPhoto(image: UIImage(named: "Splash"), ratio: 4 / 3).taped(-2.5, when: posed).frame(width: 168)
                        }
                        .padding(.vertical, T.s3)
                        Button(posed ? "Ôter" : "Poser") { posed.toggle() }.buttonStyle(ActStyle())
                    }
                    part("Les étiquettes") { ForEach(PhotoMark.allCases, id: \.self) { PhotoTag(mark: $0) } }
                    part("Sans photo") {
                        HStack(alignment: .top, spacing: T.s3) { PrintedPhoto(urls: [], key: "a"); PrintedPhoto(urls: [], key: "b"); PrintedPhoto(urls: [], key: "a", ratio: PhotoFrame.square) }
                        PrintedPhoto(urls: [], key: "b", ratio: PhotoFrame.landscape)
                    }
                    part("Adresse morte, puis papier rayé") {
                        HStack { PrintedPhoto(urls: [Site.base.appendingPathComponent("media/absente.webp")], key: "a"); T.paperLo.overlay { Hatch().stroke(T.cobalt.opacity(0.07), lineWidth: 1) }.clipped().aspectRatio(0.8, contentMode: .fit) }
                    }
                }
                .padding(T.s4).id(round)
            }
            .background(T.crema.ignoresSafeArea())
            .navigationDestination(for: CafeRoute.self) { route in
                if let cafe = cafes.first(where: { $0.route == route }) { FlightPage(cafe: cafe, path: $path).modifier(PhotoZoom(id: route)) }
            }
        }
        .photoFlights().environment(\.photoSpace, space)
        .task { cafes = (try? await Cafes.load()) ?? [] }
    }
    private func part<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View { VStack(alignment: .leading, spacing: T.s3) { SectionTitle(text: title); content() } }
}

private struct FlightCard: View {
    let cafe: Cafe, mark: PhotoMark?
    @Binding var path: [CafeRoute]
    @Environment(\.photoFlight) private var flight
    var body: some View {
        Button { if let flight { flight.open(cafe.route) { path.append(cafe.route) } } else { path.append(cafe.route) } } label: {
            VStack(alignment: .leading, spacing: T.s2) {
                PrintedPhoto(cafe.photo, key: cafe.slug, framing: .card(mark, key: cafe.slug)).source(of: cafe.route).photoTag(mark)
                Text(cafe.shortName).font(.headline).foregroundStyle(T.cobalt)
            }
        }
        .buttonStyle(PressStyle())
    }
}

private struct FlightPage: View {
    let cafe: Cafe
    @Binding var path: [CafeRoute]
    @Environment(\.photoFlight) private var flight
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s4) {
                PrintedPhoto(cafe.photo, key: cafe.slug, width: 1080, ratio: PhotoFrame.square).landing(for: cafe.route)
                Text(cafe.shortName.poster).font(.poster).foregroundStyle(T.cobalt).padding(.horizontal, T.s4)
                Button("Retour en case") { if let flight { flight.back(cafe.route, pop: leave) } else { leave() } }.buttonStyle(ActStyle(main: true)).padding(.horizontal, T.s4)
            }
        }
        .background(T.crema.ignoresSafeArea())
    }
    private func leave() { if !path.isEmpty { path.removeLast() } }
}

#Preview { AmePhotoDemo() }
#endif
