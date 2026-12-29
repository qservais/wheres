import SwiftUI

// Les pages du livret, sauf celle des tampons (PassportPages.swift) : la ville en cours, ses quartiers, la semaine, les villes. Une composition chacune.

/// Le titre d'une page, et au feutre, en face, où l'on en est.
struct FeuilleTitle: View {
    let text: String
    var note: String?
    /// Une note courte tient sur sa ligne, et c'est le titre qui passe à la ligne ; une longue en prend deux.
    static func short(_ note: String?) -> Bool { (note ?? "").count < 14 }
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        let line = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s1)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: T.s2))
        line {
            let short = Self.short(note)
            SectionTitle(text: text).frame(maxWidth: big || short ? .infinity : nil, alignment: .leading).layoutPriority(1)
            if let note {
                felt(note).fixedSize(horizontal: !big && short, vertical: false).rotationEffect(.degrees(big ? 0 : -2.5))
                    .frame(maxWidth: big || short ? nil : .infinity, alignment: .trailing) // longue, elle prend ce que le titre laisse
            }
        }
    }
    private func felt(_ note: String) -> some View {
        Text(note).font(Annotation.font(17)).foregroundStyle(T.tomateText).multilineTextAlignment(size.isAccessibilitySize ? .leading : .trailing).lineLimit(2).minimumScaleFactor(0.8)
    }
}

// MARK: La ville

/// La ville en cours : son nom en affiche sur l'aplat, son timbre, une case par café ; dessous, le prochain sticker et la suite.
struct VillePage: View {
    let passport: Passport
    let open: (Passport.Slot) -> Void
    var body: some View {
        if let city = passport.active {
            if city.complete { VilleComplete(city: city, art: Self.finished[city.slug]) }
            else { VilleEnCours(city: city, next: passport.next, open: open) }
        } else { VilleVierge() }
    }
    /// Le dessin d'une ville complète, comme sur le site (CITY_COMPLETE_STICKERS, src/lib/stickers.ts) : l'API ne le donne pas. Une autre ville : son timbre.
    private static let finished = ["liege": "/brand/stickers/png/06-city-complete-liege.png"]
    /// Le prochain sticker est-il déjà montré par cette page ?
    static func shows(_ p: Passport) -> Bool { p.next != nil && p.active.map { !$0.complete && $0.cafes > 0 } ?? false }
}

private struct VilleEnCours: View {
    let city: Passport.City
    let next: (goal: Passport.Goal, text: String)?
    let open: (Passport.Slot) -> Void
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        PageFace(inset: false) {
            VStack(spacing: 0) {
                VilleHead(city: city, goal: Livret.palier(next?.goal, in: city.slug))
                if city.cafes == 0 { VilleDepart() } else { suite }
            }
        }
    }
    private var suite: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Très grand texte : l'action d'abord, elle reste au-dessus de la barre.
            if size.isAccessibilitySize { explore; goal.padding(.top, T.s4) } else { goal; Spacer(minLength: T.s1); explore }
        }
        .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s3).padding(.bottom, size.isAccessibilitySize ? T.s4 : 0).frame(maxHeight: .infinity)
    }
    @ViewBuilder private var goal: some View {
        if let next { NextSticker(goal: next.goal, text: next.text, side: 108, open: open) }
        else if let hint = city.progress?.hint { Text(hint).font(.body.bold()).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
    }
    private var explore: some View {
        Button { router.go(city.path + "?nonvisites=1#toutes") } label: { Label("Continuer à explorer", kit: .explore) }.buttonStyle(ActStyle(main: true))
            .accessibilityLabel("Explorer \(city.name), les cafés pas encore visités").accessibilityInputLabels(["Continuer à explorer", "Explorer \(city.name)"])
    }
}

/// L'aplat Cobalt du haut. Le timbre a sa colonne : le nom de la ville ne passe jamais dessous.
private struct VilleHead: View {
    let city: Passport.City
    let goal: Int?
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(alignment: .top, spacing: T.s2) {
                VStack(alignment: .leading, spacing: T.s2) {
                    Text("Ma ville en cours").font(.subheadline.bold()).dynamicTypeSize(...DynamicTypeSize.accessibility3) // au-delà, elle dominerait le nom de la ville
                    PosterFit(city.name, tone: .cobalt, cap: 92, budget: big ? nil : 84, lines: 1...2, slams: false)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if city.stamp != nil, !big { StickerArt(path: city.stamp, side: 88).rotationEffect(.degrees(6)).padding(.top, -T.s2) }
            }
            Spacer(minLength: 0)
            VilleCount(city: city, ink: T.miel).dynamicTypeSize(...DynamicTypeSize.accessibility3)
            if let p = city.progress, p.target > 0 { CityCells(done: p.current, of: p.target, goal: goal).accessibilityHidden(true) } // le compte est écrit
        }
        .foregroundStyle(T.crema)
        .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, T.s4)
        .frame(maxWidth: .infinity, minHeight: 232, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true) // la place en trop va dessous : jamais de vide entre le nom et le compte
        .background { ZStack { T.cobalt; Trame(.grain, tone: .cobalt) } }
    }
}

/// « 12 cafés sur 38 » : le nombre en Bowlby, la suite en texte.
private struct VilleCount: View {
    let city: Passport.City
    let ink: Color
    @ScaledMetric(relativeTo: .title2) private var tall: CGFloat = 25
    var body: some View {
        let n = city.progress?.current ?? city.cafes, one = n < 2
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(tight: n.formatted(.number.locale(Locale(identifier: "fr_BE"))), size: tall).font(.custom("BowlbyOne-Regular", fixedSize: tall)).foregroundStyle(ink)
            Text(city.progress.map { "\(one ? "café" : "cafés") sur \($0.target)" } ?? (one ? "café exploré" : "cafés explorés")).font(.subheadline.bold())
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Self.spoken(city))
    }
    static func spoken(_ city: Passport.City) -> String {
        let count = city.progress.map { "\(plural($0.current, "café", "cafés")) sur \($0.target)" } ?? plural(city.cafes, "café exploré", "cafés explorés")
        return city.complete ? count + ". Ville complète." : count
    }
}

/// Le prochain sticker, imprimé d'avance en une encre, et ce qu'il reste à faire.
struct NextSticker: View {
    let goal: Passport.Goal
    let text: String
    let side: CGFloat
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let line = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
        Button { open(.toWin(goal)) } label: {
            line {
                StickerSlot(art: goal.art, id: goal.id, side: side).frame(width: side, height: side)
                Text(Self.phrase(text))
                    .font(.body.weight(.heavy)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .leading)
        }
        .buttonStyle(PressStyle()).accessibilityElement(children: .combine)
    }
    /// Le site écrit « Encore 7 pour Liège · Carnet complet. » : le point médian restait seul en bout de ligne. On dit « pour Carnet complet, à Liège. »
    private static func phrase(_ text: String) -> String {
        guard let pour = text.range(of: " pour "), let dot = text.range(of: "·", range: pour.upperBound..<text.endIndex) else { return text }
        let city = text[pour.upperBound..<dot.lowerBound].trimmingCharacters(in: .whitespaces)
        var name = text[dot.upperBound...].trimmingCharacters(in: .whitespaces)
        if name.hasSuffix(".") { name.removeLast() }
        guard !city.isEmpty, !name.isEmpty else { return text }
        return "\(text[..<pour.upperBound])\(name), à\u{00A0}\(city)."
    }
}

/// Aucun café encore : le grain tamponne déjà son passeport.
private struct VilleDepart: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if size.isAccessibilitySize { find.padding(.bottom, T.s4) } // l'action d'abord : sous la phrase, la barre la cachait
            HStack(spacing: T.s3) {
                if !size.isAccessibilitySize { GrainView(.checkIn).frame(width: 104, height: 104).accessibilityHidden(true) }
                Text("Pousse la porte d’un café, puis touche le tampon jaune.").font(.subheadline.weight(.heavy)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            }
            if !size.isAccessibilitySize { Spacer(minLength: T.s2); find }
        }
        .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s3).padding(.bottom, size.isAccessibilitySize ? T.s4 : 0).frame(maxHeight: .infinity)
    }
    private var find: some View { Button { router.choose(.home) } label: { Label("Trouver un café", kit: .explore) }.buttonStyle(ActStyle(main: true)) }
}

/// La première fois : une vraie page de garde, sans un chiffre.
private struct VilleVierge: View {
    var body: some View {
        PageFace(inset: false) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    PosterFit("Ton passeport est vierge", tone: .cobalt, cap: 58, budget: 188, lines: 2...3, slams: false)
                    Spacer(minLength: 0)
                }
                .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.vertical, 20)
                .frame(maxWidth: .infinity, minHeight: 232, alignment: .topLeading)
                .background { ZStack { T.cobalt; Trame(.grain, tone: .cobalt) } }
                VilleDepart()
            }
        }
    }
}

/// Toutes les cases sont pleines : la page entière passe au Miel.
private struct VilleComplete: View {
    let city: Passport.City
    let art: String?
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        PageFace(tone: T.miel, corner: T.cobalt, inset: false) {
            VStack(alignment: .leading, spacing: T.s3) {
                PosterFit(city.name, tone: .miel, cap: 96, budget: big ? nil : 120, lines: 1...2, slams: false)
                // Les cases pleines et la note au feutre disent le compte ; sans cible connue, il s'écrit.
                if let p = city.progress, p.target > 0 { CityCells(done: p.current, of: p.target, goal: nil, tone: .miel, label: VilleCount.spoken(city)) }
                else { VilleCount(city: city, ink: T.espresso).foregroundStyle(T.cobalt) }
                Spacer(minLength: 0)
                trophy.frame(maxWidth: .infinity)
                Spacer(minLength: 0)
                foot(big)
            }
            .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s4).padding(.bottom, big ? T.s4 : 0).frame(maxHeight: .infinity)
            .background { ZStack { T.miel; Trame(.grain, tone: .miel) } }
        }
    }
    @ViewBuilder private var trophy: some View {
        if let art { StickerView(art: art, id: "city-complete-\(city.slug)", side: 196, tilted: false, label: "Sticker de la ville complète").rotationEffect(.degrees(-6)).frame(height: 140) }
        else if city.stamp != nil { StickerArt(path: city.stamp, side: 176).rotationEffect(.degrees(-6)).frame(height: 140) }
    }
    private func foot(_ big: Bool) -> some View {
        let line = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: T.s2)) : AnyLayout(HStackLayout(spacing: T.s3))
        return line {
            if let p = city.progress {
                Text("les \(p.target), tous\u{00A0}!").font(Annotation.font(18)).foregroundStyle(T.espresso).rotationEffect(.degrees(big ? 0 : -3)).fixedSize(horizontal: false, vertical: true).accessibilityHidden(true)
            }
            Button("Voir les cafés") { router.go(city.path) }.buttonStyle(ActStyle())
        }
    }
}

// MARK: Les quartiers

/// L'album des quartiers : imprimés d'avance en une encre, en couleurs une fois gagnés. Leur place ne bouge pas.
struct QuartiersPage: View {
    let city: String
    let slots: [Passport.Slot]
    let at: Int
    let room: CGFloat
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let big = size.isAccessibilitySize, held = slots.filter { if case .held = $0 { true } else { false } }.count
        let page = Livret.part(slots, at, Livret.quartiersParPage), columns = big ? 1 : page.full > 4 ? 3 : 2 // quatre au plus : deux colonnes, en plus grand
        let side = big ? 120 : min(columns == 2 ? 118 : 100, (room - T.s2 * CGFloat(columns - 1)) / CGFloat(columns))
        PageFace(tone: T.crema, corner: T.cobalt) {
            VStack(alignment: .leading, spacing: T.s3) {
                FeuilleTitle(text: "Quartiers de \(city)", note: "\(held) sur \(slots.count)")
                Rangs(columns: columns, gap: T.s2, rowGap: T.s3) {
                    ForEach(page.items) { s in QuartierCell(slot: s, side: side, open: open) }
                }
            }
        }
    }
}

private struct QuartierCell: View {
    let slot: Passport.Slot
    let side: CGFloat
    let open: (Passport.Slot) -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        Button { open(slot) } label: {
            VStack(spacing: T.s1) {
                drawing.frame(width: side, height: side)
                Text(slot.name).font(.footnote.bold()).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
                state
            }
            .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, minHeight: T.tap, alignment: .top).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityElement(children: .ignore).accessibilityLabel(slot.spoken).accessibilityAddTraits(.isButton)
    }
    @ViewBuilder private var drawing: some View {
        switch slot {
        case .held(let s): StickerView(art: s.art, id: s.id, side: side * 1.08) // gagné, il déborde un peu de sa place
        case .toWin(let g): StickerSlot(art: g.art, id: g.id, side: side * 0.98)
        }
    }
    @ViewBuilder private var state: some View {
        switch slot {
        case .held: Text("Gagné".poster).font(.custom("BowlbyOne-Regular", size: 13, relativeTo: .footnote)).padding(.horizontal, T.s2).padding(.top, size.isAccessibilitySize ? T.s2 : 3).background(T.miel) // l'accent a sa place dans l'étiquette
        case .toWin(let g): Text("\(g.current)/\(g.target)").font(.custom("BowlbyOne-Regular", size: 15, relativeTo: .subheadline))
        }
    }
}

// MARK: La semaine

/// Un seul nombre, en très grand, et le grain à vélo à côté de lui. La quête est un billet à détacher.
struct SemainePage: View {
    let streak: Passport.Streak?
    let quest: Passport.Quest?
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        PageFace(tone: T.miel, corner: T.cobalt, inset: false) {
            VStack(alignment: .leading, spacing: T.s2) {
                SectionTitle(text: "Cette semaine")
                if let streak { Serie(streak: streak, tall: quest == nil ? 158 : quest?.done == false ? 104 : 150) }
                Spacer(minLength: 0)
                if let quest { Quete(quest: quest) }
            }
            .padding(.leading, T.s5).padding(.trailing, T.s4).padding(.top, T.s4).padding(.bottom, size.isAccessibilitySize ? T.s4 : 0).frame(maxHeight: .infinity)
            .background { ZStack { T.miel; Trame(.grain, tone: .miel) } }
        }
    }
}

private struct Serie: View {
    let streak: Passport.Streak
    /// La hauteur du nombre : le bouton de la quête lui en prend un peu.
    let tall: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(alignment: .bottom, spacing: T.s3) {
                if streak.weeks > 0 { number(big) } else { PosterFit("Pas de série en cours", tone: .miel, cap: 40, lines: 2...3, slams: false).frame(maxWidth: .infinity, alignment: .leading) }
                if !big { GrainView(.cycling).frame(width: 112, height: 112).accessibilityHidden(true) } // sa colonne à lui : il ne roule sur aucun chiffre
            }
            if streak.thisWeek, !big, !streak.joker { HStack(spacing: T.s2) { said.frame(maxWidth: .infinity, alignment: .leading); valid(big) } } // le record, en face de l'étiquette
            else {
                if streak.thisWeek { valid(big).frame(maxWidth: .infinity, alignment: big ? .leading : .trailing) }
                said
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }
    private func valid(_ big: Bool) -> some View { TapedTitle("Semaine validée", tone: .miel, tilt: big ? 0 : 1.5, size: .points(14)).allowsHitTesting(false).layoutPriority(1) }
    @ViewBuilder private var said: some View {
        if rest.isEmpty { Color.clear.frame(height: 0) } else { Text(rest).font(.footnote.weight(.semibold)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true) }
    }
    private func number(_ big: Bool) -> some View {
        VStack(alignment: .leading, spacing: T.s2) {
            // Très grand texte : `PosterFit` s'arrête à 48, et le nombre devenait plus petit que ses mots.
            if big { Text(tight: "\(streak.weeks)", size: 96).font(.custom("BowlbyOne-Regular", fixedSize: 96)).foregroundStyle(T.espresso).lineLimit(1).minimumScaleFactor(0.4).padding(.top, -96 * 0.28).padding(.bottom, -96 * 0.38) }
            else { PosterFit("\(streak.weeks)", tone: .miel, cap: 158, budget: tall, lines: 1...1, ink: T.espresso, slams: false) }
            Text(streak.weeks < 2 ? "semaine de suite" : "semaines de suite").font(.body.weight(.heavy)).foregroundStyle(T.cobalt).fixedSize(horizontal: false, vertical: true)
            if !big { Scribble(.underline, width: 140, tone: .miel) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func weeks(_ n: Int) -> String { plural(n, "semaine", "semaines") }
    private var spoken: String { [streak.weeks > 0 ? "Série de \(weeks(streak.weeks))." : "Pas de série en cours.", streak.thisWeek ? "Semaine validée." : "", rest].filter { !$0.isEmpty }.joined(separator: " ") }
    private var rest: String {
        var out = streak.thisWeek ? [] : [streak.weeks > 0 ? "Un café confirmé sur place avant dimanche la prolonge." : "Un café confirmé sur place cette semaine en lance une."]
        if streak.joker { out.append("Joker utilisé\u{00A0}: la semaine sautée est pardonnée.") }
        if streak.best > streak.weeks { out.append("Record\u{00A0}: \(weeks(streak.best)).") }
        return out.joined(separator: " ")
    }
}

/// La quête de la semaine : un billet, sa prime sur le talon.
private struct Quete: View {
    let quest: Passport.Quest
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let big = size.isAccessibilitySize
        VStack(alignment: .leading, spacing: T.s2) {
            HStack(spacing: T.s3) {
                VStack(alignment: .leading, spacing: T.s1) {
                    Text(quest.label).font(.subheadline.weight(.heavy)).fixedSize(horizontal: false, vertical: true)
                    Text(big || quest.done ? sentence : "Une visite confirmée sur place avant dimanche soir.").font(.footnote).fixedSize(horizontal: false, vertical: true) // la prime est sur le talon
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !big { talon }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("Quête de la semaine. \(quest.label). \(sentence)")
            if !quest.done { Button(quest.cta) { router.go(quest.href) }.buttonStyle(SmallAct()) }
        }
        .foregroundStyle(T.cobalt).padding(T.s3).frame(maxWidth: .infinity, alignment: .leading)
        .background { Billet().fill(T.paperHi) }.overlay { Billet().stroke(T.cobalt, lineWidth: T.stroke) }
    }
    /// Derrière la perforation : la prime, ou la coche une fois versée.
    private var talon: some View {
        VStack(spacing: 0) {
            if quest.done { KitIcon(.checkCircle, size: 30) }
            else { Text("\(quest.woffees)").font(.custom("BowlbyOne-Regular", size: 26, relativeTo: .title2)).foregroundStyle(T.espresso).lineLimit(1).minimumScaleFactor(0.6) }
            Text(quest.woffees < 2 ? "woffee" : "woffees").font(.footnote.bold()).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(width: 64).padding(.leading, T.s3).frame(minHeight: 58)
        .overlay(alignment: .leading) { Perforation().stroke(T.cobalt, style: StrokeStyle(lineWidth: 2, dash: [5, 4])).frame(width: 2) }
    }
    private struct Perforation: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } } }
    private var sentence: String {
        let prime = plural(quest.woffees, "woffee", "woffees")
        return quest.done ? "Réussie. Prime de \(prime) versée. Prochaine quête lundi." : "Une visite confirmée sur place avant dimanche soir, et c’est \(prime)."
    }
}
/// Un billet : deux encoches rondes, à mi-hauteur.
private struct Billet: Shape {
    func path(in r: CGRect) -> Path {
        let n: CGFloat = 7
        return Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY - n))
            p.addArc(center: CGPoint(x: r.maxX, y: r.midY), radius: n, startAngle: .degrees(270), endAngle: .degrees(90), clockwise: true)
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY + n))
            p.addArc(center: CGPoint(x: r.minX, y: r.midY), radius: n, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: true)
            p.closeSubpath()
        }
    }
}

// MARK: Les villes

/// Les timbres des villes, collés en quinconce comme sur une enveloppe.
struct VillesPage: View {
    let cities: [Passport.City]
    let count: Int
    let room: CGFloat
    @EnvironmentObject private var router: AppRouter
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        PageFace(tone: T.crema, corner: T.cobalt) {
            VStack(alignment: .leading, spacing: size.isAccessibilitySize ? T.s4 : 0) {
                FeuilleTitle(text: "Mes villes", note: plural(count, "ville", "villes")).padding(.bottom, T.s4)
                ForEach(Array(cities.enumerated()), id: \.element.id) { n, c in
                    Button { router.nav.push(.passport(.city(c.slug))) } label: { VilleTimbre(city: c, right: !n.isMultiple(of: 2), side: min(164, room * 0.55)) }
                        .buttonStyle(PressStyle()).accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct VilleTimbre: View {
    let city: Passport.City
    /// Le timbre passe à droite, une ligne sur deux.
    let right: Bool
    let side: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        if size.isAccessibilitySize { VStack(alignment: .leading, spacing: T.s2) { words(.leading) }.frame(maxWidth: .infinity, alignment: .leading) }
        else {
            HStack(spacing: T.s3) {
                if !right { stamp }
                words(right ? .trailing : .leading).frame(maxWidth: .infinity, alignment: right ? .trailing : .leading)
                if right { stamp }
            }
        }
    }
    private var stamp: some View {
        ZStack {
            if city.stamp != nil { StickerArt(path: city.stamp, side: side) }
            else { Image(decorative: "Visa-city-generic").resizable().scaledToFit().foregroundStyle(T.cobalt).frame(width: side * 0.7, height: side * 0.7) }
        }
        .rotationEffect(.degrees(right ? 3 : -3)).frame(width: side, height: side * 0.7) // un dessin debout déborde sur ses voisins, comme collé à la main
    }
    private func words(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 2) {
            PosterText(text: city.name, font: .custom("BowlbyOne-Regular", size: 18, relativeTo: .title3)).minimumScaleFactor(0.7)
            Text(count).font(.footnote.bold()).fixedSize(horizontal: false, vertical: true)
            Text(state).font(.footnote)
        }
        .foregroundStyle(T.cobalt).multilineTextAlignment(right ? .trailing : .leading)
    }
    private var count: String { city.progress.map { "\(plural($0.current, "café", "cafés")) sur \($0.target)" } ?? plural(city.cafes, "café exploré", "cafés explorés") }
    private var state: String { city.complete ? "Ville complète" : city.discovered ? "Ville découverte" : "À découvrir" }
}
