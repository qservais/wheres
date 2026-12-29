import SwiftUI

/// La page d'identité du passeport : papier clair, photo, nom, date, posée un peu de travers. La même dans Moi et au Passeport.
/// Une donnée absente fait disparaître sa ligne. Sans nom : la page vierge d'un invité, en pointillés.
struct IdentityPage: View {
    let name: String
    let initial: String
    /// Le numéro de membre, tel que l'API l'écrit.
    let number: String?
    /// « Octobre 2026 ».
    let since: String?
    /// L'aplat derrière l'initiale.
    let tone: Tone
    /// La photo du membre ; sans elle, son initiale.
    let photo: UIImage?
    /// Les deux lignes de lecture de `/api/me/document/`. Un décor.
    let mrz: [String]
    @Environment(\.dynamicTypeSize) private var type

    init(name: String, initial: String, number: String?, since: String?, tone: Tone = .praline, photo: UIImage? = nil, mrz: [String] = []) {
        self.name = name; self.initial = initial; self.number = number; self.since = since; self.tone = tone; self.photo = photo; self.mrz = mrz
    }

    var body: some View {
        let tall = type.isAccessibilitySize
        VStack(alignment: .leading, spacing: T.s3) {
            head
            SideBySide(gap: 14, stacked: T.s3) { portrait; facts }
            reading
        }
        .padding(.horizontal, T.s4).padding(.top, T.s2).padding(.bottom, T.s4)
        .frame(maxWidth: .infinity, minHeight: tall ? nil : 248, alignment: .topLeading)
        .foregroundStyle(T.cobalt).background(T.paperHi)
        .overlay { if !blank, type <= .xLarge { GeometryReader { g in if g.size.width >= 340 { seal } } } } // plus étroit ou plus grand, il couvrirait la date
        .background { Rectangle().fill(T.espresso.opacity(0.2)).offset(x: 2, y: 4) } // l'ombre du papier, à plat
        .rotationEffect(.degrees(tall ? 0 : -1.4))
        .accessibilityElement(children: .ignore).accessibilityLabel(spoken)
    }

    private var blank: Bool { name.isEmpty }

    private var head: some View {
        VStack(alignment: .leading, spacing: 3) {
            SideBySide(alignment: .firstTextBaseline, gap: T.s2, stacked: 0) {
                PosterText(text: "Passeport café", font: Self.small).frame(maxWidth: .infinity, alignment: .leading)
                if let number, !blank { Text(number).font(Self.small).lineLimit(1).minimumScaleFactor(0.6) }
            }
            Rectangle().fill(T.cobalt).frame(height: T.stroke)
        }
    }
    private static let small = Font.custom("BowlbyOne-Regular", size: DesignTokens.fsXs, relativeTo: .footnote)

    @ViewBuilder private var portrait: some View {
        if blank { EmptySlot(.rect).frame(width: 104, height: 122) }
        else {
            tone.ground.frame(width: 104, height: 122).overlay {
                if let photo { Image(uiImage: photo).resizable().scaledToFill() }
                else { Text(initial.poster).font(.custom("BowlbyOne-Regular", fixedSize: 84)).foregroundStyle(tone.title).fixedSize().offset(y: 3) }
            }
            .clipped()
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: T.s2) {
            if blank {
                Text("Pseudo").font(.footnote).foregroundStyle(T.muted); EmptyLine(width: 160, height: 26)
                Text("Membre depuis").font(.footnote).foregroundStyle(T.muted); EmptyLine(width: 110)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pseudo").font(.footnote).foregroundStyle(T.muted)
                    PosterFit(Self.cut(name), cap: type.isAccessibilitySize ? 48 : 28, lines: 1...2, slams: false)
                }
                if let since {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Membre depuis").font(.footnote).foregroundStyle(T.muted)
                        Text(since).font(.subheadline.weight(.semibold))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Un long pseudo sans espace passe à la ligne après son tiret le plus central.
    private static func cut(_ name: String) -> String {
        guard name.count > 9, !name.contains(" ") else { return name }
        let half = name.count / 2, dashes = name.indices.filter { name[$0] == "-" && $0 != name.startIndex && name.index(after: $0) != name.endIndex }
        guard let at = dashes.min(by: { abs(name.distance(from: name.startIndex, to: $0) - half) < abs(name.distance(from: name.startIndex, to: $1) - half) }) else { return name }
        return name[...at] + "\n" + name[name.index(after: at)...]
    }

    /// 44 signes par ligne, d'un seul corps : elles tiennent dans la page, quelle que soit la taille de texte.
    @ViewBuilder private var reading: some View {
        if !mrz.isEmpty, !blank {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(mrz.indices, id: \.self) { Text(mrz[$0]).font(.system(size: 12.4, weight: .semibold, design: .monospaced)).lineLimit(1).minimumScaleFactor(0.4) }
            }
        } else if blank, !type.isAccessibilitySize {
            VStack(alignment: .leading, spacing: T.s2) { EmptyLine(width: 300, height: 10); EmptyLine(width: 300, height: 10) }
        }
    }

    /// Le cachet de membre du kit, en une encre.
    private var seal: some View {
        Image(decorative: "Identity-member").resizable().scaledToFit().frame(width: 88).foregroundStyle(T.cobalt)
            .rotationEffect(.degrees(12)).padding(.trailing, T.s2).padding(.bottom, mrz.isEmpty ? T.s3 : long ? 62 : 52)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).allowsHitTesting(false)
    }
    private var long: Bool { Self.cut(name).contains("\n") || (name.count > 11 && name.contains(" ")) }

    private var spoken: String {
        blank ? "Passeport café, vierge" : ["Passeport café", name, since.map { "membre depuis \($0.lowercased())" }, number.map { "numéro \($0)" }].compactMap { $0 }.joined(separator: ", ")
    }
}
