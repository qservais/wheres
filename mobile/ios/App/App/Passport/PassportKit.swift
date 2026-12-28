import SwiftUI
import UIKit

// L'encre et le papier du Passeport : le cachet d'un passage, un sticker, des rangées dont la dernière se centre.

extension Cachet.Ink { var color: Color { switch self { case .tomate: T.tomate; case .cobalt: T.cobalt; case .espresso: T.espresso } } }

/// Le contour d'un cachet : les dix matrices du site, en traits.
private struct CachetEdge: Shape {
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

/// Le cachet d'un passage : son encre, sa forme, sa date. Une image : la date se lit à côté, et VoiceOver ne la répète pas.
struct CachetView: View {
    let id: String
    let day: String?
    let side: CGFloat
    /// Une visite notée, sans confirmation : une encre presque à sec. Le statut s'écrit toujours à côté.
    var pale = false
    /// Le tampon d'un bon : ce mot, et sa date dessous, toujours dans la même matrice et la même encre.
    var word: String?
    /// De 1, à peine frappée et chargée au bord, à 0, sèche.
    var wet = 0.0
    var body: some View {
        let c = Cachet(id), text = Jour.cachet(day), frame = word == nil ? c.frame : .roundrect
        // Petit, l'année passerait sur l'anneau : le jour et le mois suffisent, la date entière se lit à côté. Le losange, étroit en haut, y vient plus tôt.
        let sharp = c.frame == .lozenge, tiny = side < (sharp ? 82 : 60) && text.day != nil, small = tiny ? side * (sharp ? 0.15 : 0.18) : max(11, side * 0.135)
        ZStack {
            CachetEdge(frame: frame).stroke(lineWidth: side * (0.044 + 0.016 * wet)).opacity(0.32 + 0.3 * wet) // l'encre bave un rien au bord
            CachetEdge(frame: frame).stroke(lineWidth: side * 0.032)
            CachetEdge(frame: frame).scale(0.87).stroke(lineWidth: max(0.75, side * 0.01))
            if let word {
                VStack(spacing: -side * 0.02) {
                    Text(word.poster).font(.custom("BowlbyOne-Regular", fixedSize: side * 0.165))
                    if day != nil { Text([text.day, text.month, text.year].compactMap { $0 }.joined(separator: " ").poster).font(.system(size: max(11, side * 0.09), weight: .heavy).monospacedDigit()) }
                }
                .lineLimit(1).fixedSize()
            } else {
                VStack(spacing: -side * 0.065) {
                    Text(text.month.poster).font(.system(size: small, weight: .heavy))
                    if let d = text.day { Text(d).font(.custom("BowlbyOne-Regular", fixedSize: side * (!tiny ? 0.27 : sharp ? 0.29 : 0.34))) }
                    if !tiny { Text(text.year.poster).font(.system(size: small, weight: .heavy).monospacedDigit()) }
                }
                .offset(y: c.frame == .arch ? side * 0.06 : tiny && sharp ? side * 0.045 : 0)
            }
        }
        .foregroundStyle(word == nil ? c.ink.color : T.tomate).frame(width: side, height: side)
        .mask { InkMask(ink: Encre(id, pale: pale)).padding(-side * 0.08) }
        .rotationEffect(.degrees(word == nil ? c.tilt : -9)).brightness(-0.08 * wet).opacity(pale ? 0.66 : 0.92 + 0.08 * wet) // l'encre laisse voir le papier
        .accessibilityHidden(true)
    }
}

/// Un sticker, sur fond transparent. Pas encore gagné : pâle et gris, comme sur la planche du site. Une image du membre passe par sa session.
struct StickerArt: View {
    let path: String?
    let side: CGFloat
    var won = true
    @EnvironmentObject private var router: AppRouter
    @State private var image: UIImage?
    @State private var missing = false
    var body: some View {
        ZStack {
            if let image { Image(uiImage: image).resizable().scaledToFit().transition(.opacity) }
            else if missing || path == nil {
                // Un jeton plein, à l'emblème de la maison : un contour en pointillés se lisait comme une image qui manque.
                Circle().fill(T.paperLo)
                Image("NavBean").resizable().frame(width: side * 0.44, height: side * 0.44).foregroundStyle(T.cobalt)
            }
        }
        .frame(width: side, height: side).grayscale(won ? 0 : 0.6).opacity(won ? 1 : 0.85)
        .task(id: path) {
            guard let path else { return }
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
                if named { Text(slot.name).font(.caption.weight(.semibold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
                if mixed, case .held = slot { Text("Obtenu").font(.caption).foregroundStyle(T.muted) }
                if named, case .toWin(let g) = slot { Text("\(g.current)/\(g.target)").font(.caption.monospacedDigit()).foregroundStyle(T.muted) }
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

/// Ce qui reste à faire, en encre : la part faite, puis le compte. Le compte est écrit à côté : la barre ne se lit pas.
struct InkBar: View {
    let share: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) { Capsule().fill(T.paperLo); if share > 0 { Capsule().fill(T.tomate).frame(width: max(10, g.size.width * share)) } }
        }
        .frame(height: 10).accessibilityHidden(true)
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
                Button("Fermer") { dismiss() }.buttonStyle(ActStyle())
            }
            .padding(.horizontal, T.s5).padding(.top, T.s6).padding(.bottom, T.s4).frame(maxWidth: .infinity)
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
            if heard.late { OfflineBanner(text: "Le site ne répond pas : voici ton passeport à la dernière lecture.").padding(.bottom, T.s4) }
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
