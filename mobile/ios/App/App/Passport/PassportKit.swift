import SwiftUI
import UIKit

// L'encre et le papier du Passeport : le cachet d'un passage, un sticker, des rangées dont la dernière se centre.

extension Cachet.Ink {
    /// Le rouge des cachets du site (STAMP_INKS), plus sombre que la Tomate. Pour cette encre seulement : ni texte, ni aplat.
    static let red = Color(hex: 0xA72E21)
    var color: Color { switch self { case .tomate: Self.red; case .cobalt: T.cobalt; case .espresso: T.espresso } }
}

extension Cachet.Frame {
    /// Ce que la matrice du site ajoute au cadre (stamp-renderer.ts) : son mot, et la largeur où tient la date.
    fileprivate var word: String {
        switch self {
        case .oval, .circular: "PASSEPORT CAFÉ"
        case .box: "MON PASSAGE"
        case .ticket: "CAFÉ EXPLORÉ"
        case .arch: "JOURNAL DE VOYAGE"
        case .lozenge, .octagon: "ESCALE CAFÉ"
        case .flag: "COFFEE CLUB"
        case .postmark: "JOURNAL CAFÉ"
        case .roundrect: "COFFEE TRIP"
        }
    }
    fileprivate var room: CGFloat { switch self { case .circular: 124; case .postmark: 180; default: 218 } }
}

/// Le cachet d'un passage : la matrice du site, couchée, avec son mot, sa date et son usure. `side` est sa largeur ; sa hauteur, `side * CachetView.ratio`.
/// Une image : la date se lit à côté, et VoiceOver ne la répète pas.
struct CachetView: View {
    /// Les matrices sont dessinées sur 360 × 212.
    static let ratio: CGFloat = 212 / 360
    /// Au milieu : la date ; le grain, pour un ami dont la date ne se partage pas ; rien, tant qu'aucun tampon n'est posé.
    enum Core { case date, bean, blank }

    let id: String
    let day: String?
    let side: CGFloat
    /// Une visite notée, sans confirmation : une encre presque à sec. Le statut s'écrit toujours à côté.
    var pale = false
    /// De 1, à peine frappée et chargée au bord, à 0, sèche.
    var wet = 0.0
    var core = Core.date

    var body: some View {
        let c = Cachet(id)
        inked { CachetPrint(frame: c.frame, ink: c.ink.color, day: day, core: core, part: $0, wet: wet) }
            .frame(width: side, height: side * Self.ratio)
            .overlay {
                if core == .bean { Image("NavBean").renderingMode(.template).resizable().frame(width: side * 88 / 360, height: side * 88 / 360).foregroundStyle(c.ink.color) }
            }
            .rotationEffect(.degrees(c.tilt)).brightness(-0.08 * wet).opacity(pale ? 0.85 : 0.92 + 0.08 * wet) // l'encre laisse voir le papier
            .accessibilityHidden(true)
    }
    /// Un tampon presque à sec laisse en plus des plages vides dans son cadre, toujours les mêmes pour ce passage. La date reste entière : elle se lit.
    @ViewBuilder private func inked(_ print: (CachetPrint.Part) -> CachetPrint) -> some View {
        if pale { ZStack { print(.plate).mask { InkMask(ink: Encre(id, pale: true)) }; print(.words) } } else { print(.whole) }
    }
}

/// L'empreinte, dans le repère de la matrice : le cadre, les mots, puis les points que le papier a gardés, effacés sur le cadre et la date. Le petit texte vient après : il se lit toujours.
private struct CachetPrint: View, Animatable {
    enum Part { case whole, plate, words }
    let frame: Cachet.Frame, ink: Color, day: String?, core: CachetView.Core, part: Part
    /// L'encre sèche peu à peu : la bavure se retire avec elle.
    var wet: Double
    var animatableData: Double { get { wet } set { wet = newValue } }

    var body: some View {
        Canvas { ctx, size in
            let whole = CGRect(x: 0, y: 0, width: 360, height: 212)
            ctx.scaleBy(x: size.width / 360, y: size.width / 360)
            if part != .words {
                var plate = ctx.resolve(Image("Cachet-\(frame)").renderingMode(.template))
                plate.shading = .color(ink)
                if wet > 0 { // l'encre bave un rien au bord
                    var bleed = ctx
                    bleed.opacity = 0.35 * wet
                    for d in [CGSize(width: -1.4, height: 0.8), CGSize(width: 1.4, height: -0.8)] { bleed.draw(plate, in: whole.offsetBy(dx: d.width, dy: d.height)) }
                }
                ctx.draw(plate, in: whole)
            }
            if part != .plate, core == .date { size.width < 90 ? short(ctx) : full(ctx) } // le grain se pose au-dessus : dans le Canvas, il sortait presque blanc
            ctx.blendMode = .destinationOut
            ctx.draw(ctx.resolve(Image("Usure-\(frame)").renderingMode(.template)), in: whole)
            ctx.blendMode = .normal
            if part != .plate, core == .date, size.width >= 90 { small(ctx) }
        }
    }

    /// Les quatre lignes du site, à leurs places : la date, puis les deux petites.
    private func full(_ ctx: GraphicsContext) {
        let date = self.date, round = frame == .circular
        write(date.top, ctx, y: 101, size: round ? 34 : 43, weight: .heavy, tracking: 0.5, room: frame.room)
        write(date.year, ctx, y: 139, size: round ? 27 : 33, weight: .heavy, tracking: 1, room: frame.room)
    }
    private func small(_ ctx: GraphicsContext) {
        let round = frame == .circular
        write(frame.word, ctx, y: 53, size: round ? 11 : 13, weight: .bold, tracking: round ? 0.6 : 1.8, room: round ? 98 : 218)
        write("WHERE’S COFFEE?", ctx, y: 163, size: 12, weight: .bold, tracking: 1.6, room: round ? 128 : 218)
    }
    /// Tout petit, seuls le jour et le mois se lisent encore : ils prennent la place, la date entière est écrite à côté.
    private func short(_ ctx: GraphicsContext) {
        write(date.top, ctx, y: 126, size: 58, weight: .heavy, tracking: 0, room: frame == .circular ? 148 : frame == .postmark ? 192 : 212)
    }

    /// « 05 DÉC. » et « 2026 » ; au mois près, « DÉC. » ; sinon « DATE INCONNUE ».
    private var date: (top: String, year: String) {
        let d = Jour.cachet(day)
        guard d.year.first?.isNumber == true else { return ("DATE", "INCONNUE") }
        let month = d.month == "avril" ? "avr." : d.month // l'abrégé du site
        return ([d.day.map { $0.count < 2 ? "0" + $0 : $0 }, month].compactMap { $0 }.joined(separator: " ").poster, d.year)
    }

    /// Une ligne centrée, posée sur sa ligne de base. Trop longue pour la matrice, elle se resserre en largeur, comme `textLength` du site.
    private func write(_ text: String, _ ctx: GraphicsContext, y: CGFloat, size: CGFloat, weight: Font.Weight, tracking: CGFloat, room: CGFloat) {
        let design: Font.Design = frame == .postmark ? .monospaced : .default
        let line = ctx.resolve(Text(text).font(.system(size: size, weight: weight, design: design)).tracking(tracking).foregroundColor(ink))
        let free = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude), box = line.measure(in: free)
        var here = ctx
        here.translateBy(x: 180, y: y - line.firstBaseline(in: free))
        here.scaleBy(x: min(1, room / max(1, box.width)), y: 1)
        here.draw(line, in: CGRect(x: (tracking - box.width) / 2, y: 0, width: box.width + 1, height: box.height))
    }
}

/// Un sticker, sur fond transparent. Pas encore gagné : son dessin public en une encre Cobalt, comme sur la planche. Une image du membre passe par sa session.
struct StickerArt: View {
    let path: String?
    let side: CGFloat
    var won = true
    var body: some View {
        if won { StickerColors(path: path, side: side) } else { StickerSlot(art: path, id: path ?? "", side: side * 0.94).frame(width: side, height: side) }
    }
}

private struct StickerColors: View {
    let path: String?
    let side: CGFloat
    @EnvironmentObject private var router: AppRouter
    @State private var image: UIImage?
    @State private var missing = false
    /// Embarqué : le timbre de Liège est là dès la première image, même sans réseau.
    private var bundled: UIImage? { path == "/brand/city-stamps/png/liege.png" ? UIImage(named: "TimbreLiege") : nil }
    var body: some View {
        ZStack {
            if let image = bundled ?? image { Image(uiImage: image).resizable().scaledToFit() }
            else if missing || path == nil {
                // Un jeton plein, à l'emblème de la maison : un contour en pointillés se lisait comme une image qui manque.
                Circle().fill(T.paperLo)
                Image("NavBean").resizable().frame(width: side * 0.44, height: side * 0.44).foregroundStyle(T.cobalt)
            }
        }
        .frame(width: side, height: side)
        .task(id: path) {
            guard let path, bundled == nil else { return }
            image = path.hasPrefix("/api/") ? await router.passport.image(path) : await RemoteImage.load(Site.media(path) ?? Site.base, side: side)
            missing = image == nil && !Task.isCancelled
        }
        .accessibilityHidden(true)
    }
}

/// Une page du livret du Passeport : le papier, le pli et le coin de `PageFace` (Ame/Livret.swift), mais son pied dit le chapitre et la page dans ce
/// chapitre (« Décembre · 1/3 », « Quartiers · 1/2 »), jamais le numéro de la feuille : la couverture compte des cafés, la page des quartiers compte
/// des quartiers, et le pied ne compte plus du papier. Le numéro reste dit par VoiceOver, qui en a besoin pour se repérer. Hors d'un livret, sans pied.
struct Feuillet<Content: View>: View {
    var tone: Color = T.paperHi
    /// Le pied et le pli : Cobalt sur le papier.
    var ink: Color = T.cobalt
    /// Le coin à tourner : Praline, ou Cobalt sur une page Crema ou Miel ; son chevron passe alors en Crema.
    var corner = Color(hex: DesignTokens.praline)
    /// Faux : le contenu va jusqu'aux bords et pose ses marges lui-même. Le pied garde sa place.
    var inset = true
    let foot: String
    @ViewBuilder var content: Content
    @Environment(\.leafPlace) private var place

    var body: some View {
        content
            .padding(.leading, inset ? T.s5 : 0).padding(.trailing, inset ? T.s4 : 0).padding(.top, inset ? T.s4 : 0)
            .padding(.bottom, place == nil ? (inset ? T.s4 : 0) : T.tap)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(tone)
            .overlay(alignment: .leading) { Pli().fill(ink.opacity(0.16)).frame(width: 14).allowsHitTesting(false).accessibilityHidden(true) }
            .overlay(alignment: .bottom) { if let place { pied(place) } }
            .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: 1).allowsHitTesting(false) }
    }

    /// Un dessin seulement : le livret pose ses vraies commandes par-dessus, à la même place.
    private func pied(_ p: LeafPlace) -> some View {
        HStack(spacing: 0) {
            KitIcon(.chevronLeft, size: 18).foregroundStyle(ink).frame(width: T.tap, height: T.tap).opacity(p.back ? 1 : 0)
            Text(foot).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
            KitIcon(.chevronRight, size: 18).foregroundStyle(corner == T.cobalt ? T.crema : T.cobalt).offset(x: 6, y: 6).frame(width: T.tap, height: T.tap)
                .background(alignment: .bottomTrailing) { Coin().fill(corner).frame(width: 54, height: 54) }.opacity(p.at < p.of ? 1 : 0)
        }
        .font(.footnote.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility1) // le pied garde ses 44 points, VoiceOver dit la page
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    /// Les pages serrées contre le dos : quatre filets, pas un dégradé.
    private struct Pli: Shape { func path(in r: CGRect) -> Path { Path { p in for x in stride(from: r.minX, to: r.maxX, by: 4) { p.addRect(CGRect(x: x, y: r.minY, width: 1, height: r.height)) } } } }
    private struct Coin: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.maxX, y: r.minY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); $0.addLine(to: CGPoint(x: r.minX, y: r.maxY)); $0.closeSubpath() } } }
}

/// Des cases égales, en rangées ; la dernière, incomplète, se centre. `columns` : leur nombre ; sinon des cases de `cell` points, d'un bord à l'autre.
struct Rangs: Layout {
    var columns: Int?
    var cell: CGFloat = 0
    var gap: CGFloat = 8
    var rowGap: CGFloat = 8

    private func frames(_ views: Subviews, _ width: CGFloat) -> (frames: [CGRect], height: CGFloat) {
        let n = max(1, columns ?? Int((width + gap) / (cell + gap))), w = columns == nil ? cell : (width - gap * CGFloat(n - 1)) / CGFloat(n)
        let space = columns == nil && n > 1 ? (width - cell * CGFloat(n)) / CGFloat(n - 1) : gap
        var out: [CGRect] = [], y: CGFloat = 0
        for start in stride(from: 0, to: views.count, by: n) {
            let row = start..<min(start + n, views.count), sizes = row.map { views[$0].sizeThatFits(ProposedViewSize(width: w, height: nil)) }
            let k = CGFloat(row.count), x = (width - w * k - space * (k - 1)) / 2, h = sizes.map(\.height).max() ?? 0
            for (i, s) in sizes.enumerated() { out.append(CGRect(x: x + CGFloat(i) * (w + space), y: y, width: w, height: s.height)) }
            y += h + rowGap
        }
        return (out, max(0, y - rowGap))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        return CGSize(width: width, height: frames(subviews, width).height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, f) in zip(subviews, frames(subviews, bounds.width).frames) { view.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: ProposedViewSize(width: f.width, height: nil)) }
    }
}

/// Un sticker et son nom, sur une planche : gagné, il est collé un peu de travers ; à gagner, son compte est dessous.
struct StickerCell: View {
    let slot: Passport.Slot
    let side: CGFloat
    var named = true
    /// À côté d'autres qui restent à gagner : « Obtenu » s'écrit, la couleur ne le dit pas seule.
    var mixed = false
    let open: (Passport.Slot) -> Void
    var body: some View {
        Button { open(slot) } label: {
            VStack(spacing: T.s1) {
                switch slot {
                case .held(let s): StickerArt(path: s.art, side: side).rotationEffect(.degrees(Cachet.tilt(sticker: s.id)))
                case .toWin(let g): StickerArt(path: g.art, side: side, won: false)
                }
                if named { Text(slot.name).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
                if mixed, case .held = slot { Text("Obtenu").font(.footnote).foregroundStyle(T.muted) }
                if named, case .toWin(let g) = slot { Text("\(g.current)/\(g.target)").font(.footnote.monospacedDigit()).foregroundStyle(T.muted) }
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(slot.spoken).accessibilityAddTraits(.isButton)
    }
}

extension Passport.Slot {
    var spoken: String { switch self { case .held(let s): "\(s.name), obtenu"; case .toWin(let g): "\(g.name), \(g.current) sur \(g.target)" } }
}

/// Ce qui est fait : le Miel monte dans une piste de papier cernée de Cobalt, à bouts nets. Le compte est écrit à côté : la barre ne se lit pas.
struct InkBar: View {
    let share: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                T.paperHi
                if share > 0 { T.miel.frame(width: max(8, g.size.width * min(1, share))).overlay(alignment: .trailing) { T.cobalt.frame(width: T.stroke) } }
            }
            .overlay { Rectangle().strokeBorder(T.cobalt, lineWidth: T.stroke) }
        }
        .frame(height: 12).accessibilityHidden(true)
    }
}

/// Le passeport gardé en mémoire, quand la lecture suivante rate : la cause vraie, et de quand il date.
enum PassportLate {
    @MainActor static func text(_ read: Date?) -> String {
        "\(Trouble.now.title). " + (read.map { "Ton passeport, lu \(Jour.read(Clock.now($0), now: Clock.now()))." } ?? "Ton passeport, à sa dernière lecture.")
    }
    /// Ce qui rassure quand rien n'a pu être lu.
    static let kept = "Tes tampons et tes stickers sont toujours à toi."
}

/// Un écran du membre, selon ce que le site a répondu : attente, invité, panne, contenu (et le dire s'il date).
struct MemberGate<Value: Equatable, Content: View>: View {
    let heard: Heard<Value>
    let waiting: String
    /// Le réseau est coupé, sans qu'une lecture ait encore raté : ce qu'on montre date déjà.
    var offline = false
    let retry: () -> Void
    @ViewBuilder let content: (Value) -> Content
    var body: some View {
        switch heard.shown {
        case .waiting: Waiting(label: waiting).frame(height: 320)
        case .guest: GuestPassport()
        case .failed:
            Unavailable(kept: PassportLate.kept, retry: retry).padding(.top, T.s6)
        case .ready(let value):
            if heard.late || offline { OfflineBanner(text: PassportLate.text(heard.readAt)).padding(.bottom, T.s4) }
            content(value)
        }
    }
}

/// Une ligne qui mène à un écran, natif ou du site.
struct PassportRow: View {
    let title: String
    var detail: String?
    let path: String
    @EnvironmentObject private var router: AppRouter
    var body: some View { Button { router.go(path) } label: { NavRow(title: title, detail: detail) }.buttonStyle(PressStyle()) }
}
