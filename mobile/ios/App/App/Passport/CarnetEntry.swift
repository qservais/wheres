import SwiftUI
import UIKit

// Une entrée du journal, collée dans un cahier à trous. Trois compositions, selon ce que le membre a gardé : une photo mordue par son cachet,
// quelques mots sous leur cachet, ou un nom et son cachet. Le cachet est toujours celui du passage, jamais un décor tiré au sort.

/// Les mesures du cahier. En taille d'accessibilité, la marge et les trous s'effacent : la largeur va aux mots.
enum Carnet {
    static let holes: CGFloat = 10, line: CGFloat = 32, text: CGFloat = 44, step: CGFloat = 31
    /// La place de l'onglet du mois, au bord droit : aucune commande ne passe dessous.
    static let tab: CGFloat = 24

    /// « samedi 26 », « décembre 2025 », « sans date » : le mois se lit sur l'onglet, la date entière va à VoiceOver.
    static func day(_ day: String?) -> String {
        guard let day else { return "sans date" }
        guard let date = Heure.date(day) else { return Jour.full(day).lowercased() }
        let n = Cafe.calendar.component(.day, from: date)
        return "\(Heure.jours[Heure.weekday(date)]) \(n == 1 ? "1er" : "\(n)")"
    }
}

/// Un nom en affiche dans une petite place : il prend sa taille, ou celle où aucun mot ne se coupe.
struct CarnetName: View {
    let text: String
    @ScaledMetric private var cap: CGFloat
    @Environment(\.dynamicTypeSize) private var size
    init(_ text: String, size: CGFloat = 25) { self.text = text; _cap = ScaledMetric(wrappedValue: size, relativeTo: .title3) }
    var body: some View {
        Group {
            if size.isAccessibilitySize { PosterText(text: text, font: .lead).fixedSize(horizontal: false, vertical: true) }
            else { PosterFit(text, cap: cap, lines: 1...4, slams: false) }
        }
        .accessibilityRemoveTraits(.isHeader) // un nom dans une liste n'est pas un titre de page
    }
}

/// Un trait pointillé à l'encre : la coupe entre deux entrées, ou entre deux parties d'une feuille.
struct InkDashes: View {
    var body: some View {
        Level().stroke(T.cobalt, style: StrokeStyle(lineWidth: T.stroke, dash: [6, 5])).frame(height: T.stroke).accessibilityHidden(true)
    }
    private struct Level: Shape {
        func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.minX, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } }
    }
}

/// Un passage dans le cahier. Le toucher ouvre le café ; le crayon, l'appui long et VoiceOver le corrigent.
struct CarnetEntry: View {
    let visit: Passport.Visit
    /// Lu dans la liste du guide, quand elle le sait.
    let quartier: String?
    /// La première de son mois : pas de pointillé au-dessus.
    let first: Bool
    /// Un écran étroit : les cachets laissent la moitié de la ligne aux mots.
    let tight: Bool
    let passport: PassportModel
    let open: () -> Void
    let edit: () -> Void
    @Environment(\.dynamicTypeSize) private var size

    private var big: Bool { size.isAccessibilitySize }
    private var name: String { visit.place.shortName }
    private var when: String { Jour.full(visit.day) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !first { InkDashes() }
            VStack(alignment: .leading, spacing: T.s3) {
                Button(action: open) { head.contentShape(Rectangle()) }.buttonStyle(PressStyle())
                    .accessibilityLabel(spoken).accessibilityHint("Ouvre le café").accessibilityAction(named: "Corriger le passage", edit)
                    .overlay(alignment: .topTrailing) { pencil }
                if let path = visit.photo {
                    CarnetPhoto(path: path, label: "Ta photo, \(name), \(when)", passport: passport) { if !big { seal(tight ? 150 : 178, over: true) } }
                        .onTapGesture(perform: open)
                }
                if let note = visit.note { PassageNote(text: note) }
            }
            .padding(.top, first ? T.s2 : T.s4).padding(.bottom, T.s5)
        }
        .foregroundStyle(T.cobalt).frame(maxWidth: .infinity, alignment: .leading)
        .contextMenu {
            Button(action: open) { Label("Ouvrir le café", kit: .coffee) }
            Button(action: edit) { Label("Corriger le passage", kit: .edit) }
        }
    }

    /// Sans photo, le cachet est à droite du nom, sous le crayon ; avec elle, il est sur la photo. Très grand texte : il reste au-dessus des mots.
    @ViewBuilder private var head: some View {
        if big { VStack(alignment: .leading, spacing: T.s3) { seal(178, over: false); words } }
        else if visit.photo == nil { HStack(alignment: .top, spacing: T.s2) { words; seal(tight ? 122 : 156, over: false).padding(.top, 34) } }
        else { words.padding(.trailing, T.tap + Carnet.tab) }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: T.s1) {
            Text(Carnet.day(visit.day)).font(Annotation.font(20, relativeTo: .title3)).foregroundStyle(T.tomateText)
            CarnetName(name)
            if !facts.isEmpty { Text(facts.joined(separator: "\u{00A0}· ")).font(.subheadline.weight(.semibold)) }
            if visit.status != .confirmed { Label(visit.status.label, kit: visit.status == .declared ? .visitDeclared : .visitMemory, size: 16).font(.subheadline) }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
    private var pencil: some View {
        Button(action: edit) { KitIcon(.edit, size: 20).frame(minWidth: T.tap, minHeight: T.tap).contentShape(Rectangle()) }
            .buttonStyle(PressStyle()).dynamicTypeSize(...DynamicTypeSize.accessibility1).accessibilityLabel("Corriger le passage chez \(name), \(when)")
            .padding(.trailing, big ? 0 : Carnet.tab).padding(.top, -T.s2)
    }

    private var facts: [String] { [visit.drink, quartier].compactMap { $0 } }
    private var spoken: String { ([name, when, visit.status.label] + facts).joined(separator: ", ") }

    /// `over` : il mord une photo. Un ovale de papier porte l'encre, sinon elle s'y perdrait.
    private func seal(_ side: CGFloat, over: Bool) -> some View {
        CachetView(id: visit.id, day: visit.day, side: side, pale: visit.status != .confirmed)
            .background { if over { Ellipse().fill(T.paperHi).padding(.horizontal, side * 0.03).padding(.vertical, side * 0.02).rotationEffect(.degrees(Cachet(visit.id).tilt)) } }
            .offset(x: over ? T.s2 : 0)
    }
}

/// La photo d'un passage, scotchée dans le cahier : elle demande la session et ne reste qu'en mémoire. Couchée ou debout, le bloc a la même hauteur,
/// décidée avant de la lire : rien ne saute quand elle arrive.
private struct CarnetPhoto<Seal: View>: View {
    let path: String, label: String
    @ObservedObject var passport: PassportModel
    @ViewBuilder let seal: Seal
    @State private var image: UIImage?
    @State private var failed = false
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        Group { if size.isAccessibilitySize { whole } else { taped } }
            .task(id: passport.life) { image = nil; await load() }
    }

    private var tall: Bool { image.map { $0.size.height > $0.size.width } ?? false }

    private var taped: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if failed { missing.frame(width: 246, height: 184) }
                else if tall, let image { LatePrint(image: image, ratio: 140.0 / 184).frame(width: 150) }
                else { PrintedPhoto(image: image, ratio: PhotoFrame.landscape).taped(-1.5).frame(width: 254) }
            }
            .modifier(Spoken(label: label, on: !failed))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            seal.offset(x: tall ? -T.s5 : 0).allowsHitTesting(false) // un tirage debout est étroit : le cachet va le chercher
        }
        .frame(height: 222).padding(.top, T.s2)
    }
    /// Très grand texte : la photo entière, droite, sur toute la largeur.
    @ViewBuilder private var whole: some View {
        if failed { missing.frame(maxWidth: .infinity) }
        else { PrintedPhoto(image: image, ratio: PhotoFrame.portrait).modifier(Spoken(label: label, on: true)) }
    }
    private var missing: some View {
        VStack(spacing: T.s2) {
            Text("Photo pas chargée").font(.footnote).multilineTextAlignment(.center)
            Button("Réessayer") { failed = false; Task { await load() } }.buttonStyle(SmallAct()).accessibilityLabel("Réessayer de charger la photo")
        }
        .padding(T.s3).frame(maxWidth: .infinity, maxHeight: .infinity).background { EmptySlot(.rect) }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func load() async {
        let got = await passport.image(path)
        guard !Task.isCancelled else { return }
        image = got
        failed = got == nil
    }

    private struct Spoken: ViewModifier {
        let label: String, on: Bool
        func body(content: Content) -> some View {
            if on { content.accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityAddTraits(.isImage) } else { content }
        }
    }
}

/// Un tirage debout : sa forme ne se connaît qu'avec l'image. Le papier se pose d'abord, l'image s'y imprime ensuite, comme les autres.
private struct LatePrint: View {
    let image: UIImage, ratio: CGFloat
    @State private var given = false
    var body: some View { PrintedPhoto(image: given ? image : nil, ratio: ratio).taped(1.5).onAppear { given = true } }
}

/// La reliure du cahier : des trous cernés d'encre et la marge tomate, qui défilent avec la page. Un seul écran de trous est dessiné : il avance d'un
/// trou quand on a défilé d'autant, et une longue page ne coûte pas plus qu'une courte.
struct CarnetBinding: View {
    var body: some View {
        GeometryReader { g in
            let gone = max(0, -g.frame(in: .named(GrainScroll.space)).minY)
            Column(height: 1400).equatable() // plus haut que le plus grand écran
                .offset(y: (gone / Carnet.step).rounded(.down) * Carnet.step)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    private struct Column: View, Equatable {
        let height: CGFloat
        var body: some View {
            ZStack(alignment: .topLeading) {
                Holes().fill(T.crema)
                Holes().stroke(T.cobalt, lineWidth: 1)
                T.tomate.frame(width: T.stroke).padding(.leading, Carnet.line)
            }
            .frame(width: Carnet.text, height: height, alignment: .topLeading)
        }
    }
    private struct Holes: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in for y in stride(from: r.minY + 22, to: r.maxY, by: Carnet.step) { p.addEllipse(in: CGRect(x: r.minX + Carnet.holes, y: y, width: 11, height: 11)) } }
        }
    }
}
