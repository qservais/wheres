import SwiftUI
import UIKit

// L'encre et le papier du Passeport : le cachet d'un passage, un sticker, des rangées dont la dernière se centre.

extension Cachet.Ink {
    /// Le rouge des cachets du site (STAMP_INKS), plus sombre que la Tomate. Pour cette encre seulement : ni texte, ni aplat.
    static let red = Color(hex: 0xA72E21)
    var color: Color { switch self { case .tomate: Self.red; case .cobalt: T.cobalt; case .espresso: T.espresso } }
}

/// Le contour simplifié d'un cachet carré. Ne sert plus qu'à CachetBare (ClubKit) : à ôter avec lui, CachetView(core:) le remplace.
struct CachetEdge: Shape {
    let frame: Cachet.Frame
    func path(in r: CGRect) -> Path {
        func points(_ p: [(Double, Double)]) -> Path { Path { b in b.addLines(p.map { CGPoint(x: r.minX + r.width * $0.0, y: r.minY + r.height * $0.1) }); b.closeSubpath() } }
        let wide = r.insetBy(dx: 0, dy: r.height * 0.1)
        switch frame {
        case .oval: return Path(ellipseIn: r.insetBy(dx: 0, dy: r.height * 0.06))
        case .circular, .postmark: return Path(ellipseIn: r.insetBy(dx: r.width * 0.04, dy: r.height * 0.04))
        case .box: return Path(wide)
        case .roundrect: return Path(roundedRect: wide, cornerRadius: r.width * 0.16)
        case .octagon: return points([(0.28, 0.02), (0.72, 0.02), (0.98, 0.28), (0.98, 0.72), (0.72, 0.98), (0.28, 0.98), (0.02, 0.72), (0.02, 0.28)])
        case .lozenge: return points([(0.5, -0.04), (1.04, 0.5), (0.5, 1.04), (-0.04, 0.5)])
        case .flag: return points([(0, 0.1), (1, 0.1), (0.88, 0.5), (1, 0.9), (0, 0.9), (0.12, 0.5)])
        case .arch: return Path { b in
            b.move(to: CGPoint(x: r.minX + r.width * 0.08, y: r.maxY)); b.addLine(to: CGPoint(x: r.minX + r.width * 0.08, y: r.minY + r.height * 0.42))
            b.addArc(center: CGPoint(x: r.midX, y: r.minY + r.height * 0.42), radius: r.width * 0.42, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            b.addLine(to: CGPoint(x: r.maxX - r.width * 0.08, y: r.maxY)); b.closeSubpath()
        }
        case .ticket: return Path { b in
            let n = r.height * 0.1
            b.move(to: CGPoint(x: wide.minX, y: wide.minY)); b.addLine(to: CGPoint(x: wide.maxX, y: wide.minY))
            b.addLine(to: CGPoint(x: wide.maxX, y: r.midY - n)); b.addArc(center: CGPoint(x: wide.maxX, y: r.midY), radius: n, startAngle: .degrees(270), endAngle: .degrees(90), clockwise: true)
            b.addLine(to: CGPoint(x: wide.maxX, y: wide.maxY)); b.addLine(to: CGPoint(x: wide.minX, y: wide.maxY))
            b.addLine(to: CGPoint(x: wide.minX, y: r.midY + n)); b.addArc(center: CGPoint(x: wide.minX, y: r.midY), radius: n, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: true)
            b.closeSubpath()
        }
        }
    }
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
        inked(CachetPrint(frame: c.frame, ink: c.ink.color, day: day, core: core, wet: wet))
            .frame(width: side, height: side * Self.ratio)
            .rotationEffect(.degrees(c.tilt)).brightness(-0.08 * wet).opacity(pale ? 0.66 : 0.92 + 0.08 * wet) // l'encre laisse voir le papier
            .accessibilityHidden(true)
    }
    /// Un tampon presque à sec laisse en plus des plages vides, toujours les mêmes pour ce passage.
    @ViewBuilder private func inked(_ print: CachetPrint) -> some View {
        if pale { print.mask { InkMask(ink: Encre(id, pale: true)) } } else { print }
    }
}

/// L'empreinte, dans le repère de la matrice : le cadre, les mots, puis les points que le papier a gardés, effacés partout.
private struct CachetPrint: View, Animatable {
    let frame: Cachet.Frame, ink: Color, day: String?, core: CachetView.Core
    /// L'encre sèche peu à peu : la bavure se retire avec elle.
    var wet: Double
    var animatableData: Double { get { wet } set { wet = newValue } }

    var body: some View {
        Canvas { ctx, size in
            let whole = CGRect(x: 0, y: 0, width: 360, height: 212)
            ctx.scaleBy(x: size.width / 360, y: size.width / 360)
            var plate = ctx.resolve(Image("Cachet-\(frame)").renderingMode(.template))
            plate.shading = .color(ink)
            if wet > 0 { // l'encre bave un rien au bord
                var bleed = ctx
                bleed.opacity = 0.35 * wet
                for d in [CGSize(width: -1.4, height: 0.8), CGSize(width: 1.4, height: -0.8)] { bleed.draw(plate, in: whole.offsetBy(dx: d.width, dy: d.height)) }
            }
            ctx.draw(plate, in: whole)
            switch core {
            case .date: size.width < 90 ? short(ctx) : full(ctx)
            case .bean:
                var bean = ctx.resolve(Image("NavBean").renderingMode(.template))
                bean.shading = .color(ink)
                ctx.draw(bean, in: CGRect(x: 136, y: 62, width: 88, height: 88))
            case .blank: break
            }
            ctx.blendMode = .destinationOut
            ctx.draw(ctx.resolve(Image("Usure-\(frame)").renderingMode(.template)), in: whole)
        }
    }

    /// Les quatre lignes du site, à leurs places.
    private func full(_ ctx: GraphicsContext) {
        let date = self.date, round = frame == .circular
        write(frame.word, ctx, y: 53, size: round ? 11 : 13, weight: .bold, tracking: round ? 0.6 : 1.8, room: round ? 98 : 218)
        write(date.top, ctx, y: 101, size: round ? 34 : 43, weight: .heavy, tracking: 0.5, room: frame.room)
        write(date.year, ctx, y: 139, size: round ? 27 : 33, weight: .heavy, tracking: 1, room: frame.room)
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

/// Un sticker en grand : ce que c'est, quand il a été gagné ou ce qu'il reste à faire. Les règles sont celles que le site publie.
struct StickerSheet: View {
    let slot: Passport.Slot
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dismiss) private var dismiss
    @State private var tall: CGFloat = 0
    var body: some View {
        ScrollView {
            VStack(spacing: T.s4) {
                switch slot {
                case .held(let s):
                    StickerArt(path: s.art, side: 220).rotationEffect(.degrees(Cachet.tilt(sticker: s.id)))
                    words(s.name, s.text)
                    if let day = s.awardedOn { Text("Obtenu le \(Jour.full(day))").font(.subheadline).foregroundStyle(T.muted) }
                case .toWin(let g):
                    StickerArt(path: g.art, side: 220, won: false)
                    words(g.name, g.text)
                    VStack(spacing: T.s2) { InkBar(share: g.share); Text("\(g.current) sur \(g.target)").font(.body.bold().monospacedDigit()).foregroundStyle(T.cobalt) }
                    if let href = g.href { Button("Continuer") { dismiss(); router.go(href) }.buttonStyle(ActStyle(main: true)) }
                }
            }
            .padding(.horizontal, T.s5).padding(.top, T.s6).padding(.bottom, T.s4).frame(maxWidth: .infinity)
            .overlay(alignment: .topTrailing) { CloseDisc { dismiss() }.padding(.top, T.s5).padding(.trailing, T.s4) }
            .background { GeometryReader { g in Color.clear.onAppear { tall = g.size.height }.onChange(of: g.size.height) { tall = $0 } } }
        }
        .background(T.crema.ignoresSafeArea())
        .presentationDetents(tall > 0 ? [.height(tall)] : [.medium]).presentationDragIndicator(.visible).tint(T.cobalt).covering()
    }
    private func words(_ name: String, _ text: String) -> some View {
        VStack(spacing: T.s2) {
            SectionTitle(text: name)
            if !text.isEmpty { Text(text).font(.body).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
        }
        .multilineTextAlignment(.center)
    }
}

/// Un écran du membre, selon ce que le site a répondu : attente, invité, panne, contenu (et le dire s'il date).
struct MemberGate<Value: Equatable, Content: View>: View {
    let heard: Heard<Value>
    let waiting: String
    let retry: () -> Void
    @ViewBuilder let content: (Value) -> Content
    var body: some View {
        switch heard.shown {
        case .waiting: Waiting(label: waiting).frame(height: 320)
        case .guest: GuestPassport()
        case .failed:
            Unavailable(retry: retry).padding(.top, T.s6)
        case .ready(let value):
            if heard.late { OfflineBanner(text: "Le site ne répond pas\u{00A0}: voici ton passeport à la dernière lecture.").padding(.bottom, T.s4) }
            content(value)
        }
    }
}

/// Le cadre des écrans du Passeport : fond Crema, titre dans la page, retour du système, grain au défilement, tirer pour relire.
struct PassportPage<Content: View>: View {
    let title: String
    let active: Bool
    /// Un formulaire : le titre est dans la barre (PageBar).
    var compact = false
    @ViewBuilder let content: Content
    @EnvironmentObject private var router: AppRouter
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: T.s5) {
                PageTitle(text: title)
                content
            }
            .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s6).frame(maxWidth: .infinity, alignment: .leading)
            .background(GrainProbe())
        }
        .modifier(GrainScroll(active: active))
        .refreshable { await router.passport.refresh() }
        .background(T.crema.ignoresSafeArea())
        .modifier(PageBar(title: title, compact: compact))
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
