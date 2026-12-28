import CoreText
import SwiftUI
import UIKit

// Les pièces du kit d'interface (docs/DESIGN-SYSTEM.md) en SwiftUI : pilules, pastilles, ligne d'ouverture, photo distante.
// Seuls les commandes et les sélecteurs s'arrondissent ; photos et panneaux gardent leurs bords nets.
extension Color {
    /// 0xRRGGBB, la forme des couleurs de DesignTokens (fichier généré depuis design/tokens.json).
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
}

/// Les valeurs de DesignTokens, prêtes pour SwiftUI. Rien ne se décide ici : une valeur se change dans design/tokens.json.
enum T {
    static let crema = Color(hex: DesignTokens.crema), cobalt = Color(hex: DesignTokens.cobalt), miel = Color(hex: DesignTokens.miel)
    static let tomate = Color(hex: DesignTokens.tomate), espresso = Color(hex: DesignTokens.espresso)
    static let actionH = DesignTokens.actionH, rowH = DesignTokens.rowH, tap = DesignTokens.tap, s4 = DesignTokens.s4
}

enum Kit {
    static let paperHi = Color(hex: DesignTokens.paperHi), muted = Color(hex: DesignTokens.muted)
    // Deux rôles de tokens.css que design/tokens.json ne porte pas encore : à y reprendre quand il les aura.
    /// --paper-lo : papier foncé (93 % Crema, 7 % Espresso).
    static let paperLo = Color(red: 0xE6 / 255, green: 0xDE / 255, blue: 0xCC / 255)
    /// --hairline : filet de séparation.
    static let hairline = T.cobalt.opacity(0.23)
    static let displayFont = "BowlbyOne-Regular"

    /// Bowlby One (SIL OFL 1.1, public/fonts/LICENSES.md), le fichier déjà embarqué par le widget. Inscrite à l'exécution : Info.plist reste tel quel.
    static func registerFonts() {
        guard let url = Bundle.main.url(forResource: "BowlbyOne-Regular", withExtension: "ttf") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font { .custom(Kit.displayFont, size: size, relativeTo: style) }
    static func selection() { UISelectionFeedbackGenerator().selectionChanged() }
    static func impact() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
}

/// `.act` et `.act act-main` : une pilule de 54 pt, contour Cobalt ou aplat Miel.
struct ActStyle: ButtonStyle {
    var main = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.bold())
            .foregroundStyle(T.cobalt)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: T.actionH)
            .background(Capsule().fill(main ? T.miel : Kit.paperHi))
            .overlay(Capsule().strokeBorder(T.cobalt, lineWidth: main ? 0 : 1.5))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Pastille de filtre : ronde, 44 pt, rien de coché au départ. L'état se lit au remplissage et au trait VoiceOver, pas à la couleur seule.
struct FilterChip: View {
    let label: String
    let on: Bool
    let toggle: () -> Void
    var body: some View {
        Button { Kit.selection(); toggle() } label: {
            HStack(spacing: 6) {
                if on { Image(systemName: "checkmark").font(.footnote.bold()).accessibilityHidden(true) }
                Text(label).font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(on ? T.crema : T.cobalt)
            .padding(.horizontal, 16)
            .frame(minHeight: T.tap)
            .background(Capsule().fill(on ? T.cobalt : Kit.paperHi))
            .overlay(Capsule().strokeBorder(on ? T.cobalt : Kit.hairline, lineWidth: 1.5))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension Kit {
    /// Avant iOS 26, les boutons d'une barre transparente sont des icônes nues : l'app leur donne le rond Crema du site. Depuis iOS 26, le
    /// système dessine lui-même leur fond. `-WCOldBars YES` (debug) force l'ancien rendu pour le voir sur un simulateur récent.
    static let plainBars: Bool = {
        if #available(iOS 26.0, *) {
            #if DEBUG
            return UserDefaults.standard.bool(forKey: "WCOldBars")
            #else
            return false
            #endif
        }
        return true
    }()
}

/// Le rond Crema d'un bouton posé sur la photo (`.act-round` du site), là où le système n'en dessine pas.
struct BarDisc: ViewModifier {
    func body(content: Content) -> some View {
        if Kit.plainBars { content.background(Capsule().fill(T.crema)) } else { content }
    }
}

/// `Seg` du site : les vues d'un même écran. Piste papier foncé, segment actif en pilule Cobalt, 44 pt.
struct Seg<ID: Hashable>: View {
    let label: String
    let items: [(id: ID, label: String)]
    let on: ID
    let pick: (ID) -> Void
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.id) { item in
                Button { Kit.selection(); pick(item.id) } label: {
                    Text(item.label).font(.subheadline.bold()).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                        .foregroundStyle(item.id == on ? T.crema : T.cobalt)
                        .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: T.tap)
                        .background { if item.id == on { Capsule().fill(T.cobalt) } }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.id == on ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(item.label) } // taille plafonnée : l'appui long l'agrandit
            }
        }
        .background(Capsule().fill(Kit.paperLo))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2) // au-delà, trois vues ne tiennent plus sur une ligne
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
}

/// `AttrChip` : pastille à contour fin, sans action.
struct AttrChip: View {
    let label: String
    var body: some View {
        Text(label).font(.subheadline.weight(.semibold)).foregroundStyle(T.cobalt)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Capsule().fill(Kit.paperHi)).overlay(Capsule().strokeBorder(Kit.hairline, lineWidth: 1.5))
    }
}

/// « Ouvert jusqu’à 18 h », « Fermé Rouvre demain à 8 h 30 », « Horaires à confirmer » : le texte dit l'état, le point l'accompagne.
struct OpenLine: View {
    let status: OpenStatus
    var font: Font = .subheadline
    @ScaledMetric(relativeTo: .subheadline) private var dot: CGFloat = 8
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(status.state == .closed || status.state == .tempClosed || status.state == .closedForGood ? T.tomate : T.cobalt)
                .frame(width: dot, height: dot).alignmentGuide(.firstTextBaseline) { $0[.bottom] - dot / 8 }
            (Text(status.lead).bold() + Text(status.rest.map { "  \($0)" } ?? ""))
                .font(font).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(status.spoken)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text.uppercased(with: Locale(identifier: "fr"))).font(Kit.display(20, relativeTo: .title3)).foregroundStyle(T.cobalt)
            .minimumScaleFactor(0.5) // très grand texte : un mot long rétrécit plutôt que de se couper
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

struct Hairline: View { var body: some View { Rectangle().fill(Kit.hairline).frame(height: 1) } }

/// Pastilles qui passent à la ligne.
struct Flow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        place(subviews, in: proposal.width ?? .infinity).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, point) in zip(subviews, place(subviews, in: bounds.width).points) {
            view.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
    private func place(_ subviews: Subviews, in width: CGFloat) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0, points: [CGPoint] = []
        for view in subviews {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing; row = max(row, size.height); widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + row), points)
    }
}

/// Photo du site, gardée en mémoire : au retour sur la liste, les vignettes sont déjà là.
struct RemoteImage: View {
    let url: URL?
    @State private var image: UIImage?
    @State private var missing = false

    init(url: URL?) {
        self.url = url
        _image = State(initialValue: url.flatMap { Self.cache.object(forKey: $0 as NSURL) })
    }

    var body: some View {
        Kit.paperLo
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                else if missing || url == nil { Image(systemName: "cup.and.saucer").font(.title2).foregroundStyle(Kit.muted) }
            }
            .clipped()
            .task(id: url) { // l'adresse change (vignette, puis photo du détail) : l'ancienne image reste le temps que la nouvelle arrive
                guard let url else { image = nil; return }
                if let loaded = await Self.load(url) { image = loaded; missing = false } else if !Task.isCancelled { image = nil; missing = true }
            }
            .accessibilityHidden(true)
    }

    private static let cache: NSCache<NSURL, UIImage> = { let c = NSCache<NSURL, UIImage>(); c.totalCostLimit = 96 << 20; return c }() // 96 Mo d'images décodées

    private static func load(_ url: URL) async -> UIImage? {
        if let hit = cache.object(forKey: url as NSURL) { return hit }
        guard let (data, response) = try? await URLSession.shared.data(from: url), (response as? HTTPURLResponse)?.statusCode ?? 200 == 200,
              let image = await UIImage(data: data)?.byPreparingForDisplay() else { return nil }
        cache.setObject(image, forKey: url as NSURL, cost: (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0))
        return image
    }
}

/// Ce que le grain a besoin de savoir d'un écran qui défile : où on en est, et jusqu'où on peut aller.
/// `GrainScroll` se pose sur le ScrollView, `GrainProbe` en fond de son contenu.
struct GrainProbe: View {
    struct Key: PreferenceKey {
        static var defaultValue: [Double] = []
        static func reduce(value: inout [Double], nextValue: () -> [Double]) { let next = nextValue(); if !next.isEmpty { value = next } } // un voisin sans mesure ne l'efface pas
    }
    var body: some View {
        GeometryReader { g in Color.clear.preference(key: Key.self, value: [g.frame(in: .named(GrainScroll.space)).minY, g.size.height]) }
    }
}

struct GrainScroll: ViewModifier {
    static let space = "grain"
    /// Seul l'écran du dessus parle au grain : Explorer reste vivant sous la fiche.
    let active: Bool
    @EnvironmentObject private var router: AppRouter
    /// Position du contenu au repos, en haut : lue à la première mesure, avant tout défilement.
    @State private var rest: Double?
    @State private var viewport = 0.0

    func body(content: Content) -> some View {
        content
            .coordinateSpace(name: Self.space)
            .background(GeometryReader { g in Color.clear.onAppear { viewport = g.size.height }.onChange(of: g.size.height) { viewport = $0 } })
            .onPreferenceChange(GrainProbe.Key.self) { v in
                guard active, v.count == 2 else { return }
                if rest == nil { rest = v[0] }
                router.scrolled(to: (rest ?? v[0]) - v[0], end: v[1] - viewport)
            }
    }
}
