import Foundation

/// La coupe d'un grand titre en Bowlby One, sans dessin ni police : quels mots par ligne, et à quelle taille.
/// On ne coupe qu'aux espaces, ou à un retour à la ligne écrit dans le texte : il fixe alors toute la coupe.
/// `measure` donne la largeur de l'encre d'un texte, pour une taille de 1.
enum PosterCut {
    /// `clear` : la ligne du dessus finit avant le premier accent de celle-ci. L'accent monte à côté d'elle, sans écarter les deux lignes.
    typealias Line = (text: String, size: CGFloat, clear: Bool)

    /// Bowlby One, en parts de sa taille : ses capitales, la place d'un accent au-dessus, et celle d'une cédille ou d'une virgule dessous.
    static let cap: CGFloat = 0.742, lift: CGFloat = 0.3, cedilla: CGFloat = 0.25, comma: CGFloat = 0.13
    /// L'accent d'une ligne qui en a une autre au-dessus : l'encre entière d'un É. À `lift`, il se lisait comme une cédille sous la lettre du dessus.
    static let rise: CGFloat = 0.36
    /// D'une ligne à la suivante, au moins : le jour entre deux lignes calées, et l'interligne d'une ligne qui porte un accent.
    static let gap: CGFloat = 9, step: CGFloat = 1.2

    /// Le retour à la ligne entre deux noms de même rang (« Pierreuse », « Sainte-Marguerite ») : calés, ils prennent la taille du plus petit.
    static let peer: Character = "\u{2028}"

    // MARK: Le titre calé

    /// Chaque ligne prend toute la largeur, sous `cap`. La coupe retenue est la plus encrée, sans ligne trop courte. `budget` : la hauteur à ne pas dépasser.
    static func lines(_ text: String, width: CGFloat, budget: CGFloat?, cap: CGFloat, lines count: ClosedRange<Int> = 1...3, measure: (String) -> CGFloat) -> [Line] {
        let rows = words(text), all = rows.flatMap { $0 }
        guard width > 0, cap > 0, !all.isEmpty else { return [] }
        if rows.count > 1 {
            let made = fit(rows.map { $0.joined(separator: " ") }, width, budget, cap, measure).lines
            guard text.contains(peer), let least = made.map(\.size).min() else { return made }
            return set(made.map(\.text), made.map { _ in least }, made.map { max(measure($0.text), 0.01) }, made.map { accent($0.text, measure) })
        }
        let most = min(all.count, max(1, count.upperBound)), least = min(most, max(1, count.lowerBound))
        var best: (lines: [Line], score: CGFloat) = ([], -1)
        for n in least...most {
            for cut in cuts(all[...], n) {
                let tried = fit(cut, width, budget, cap, measure)
                // Une ligne de plus doit valoir la peine : à score voisin, une fraction de point ferait basculer la coupe à chaque passe.
                if tried.score > best.score * (n > best.lines.count ? 1.05 : 1) || best.lines.isEmpty { best = tried }
            }
        }
        return best.lines
    }

    private static func fit(_ texts: [String], _ width: CGFloat, _ budget: CGFloat?, _ cap: CGFloat, _ measure: (String) -> CGFloat) -> (lines: [Line], score: CGFloat) {
        let wide = texts.map { max(measure($0), 0.01) }, accents = texts.map { accent($0, measure) }
        var sizes = wide.map { min(cap, width / $0) }
        // Un article seul s'efface devant ce qu'il annonce.
        for i in texts.indices.dropLast() where articles.contains(texts[i]) { sizes[i] = min(sizes[i], sizes[i + 1] * 0.8) }
        for i in texts.indices.dropLast() where texts[i] == "ESCALE À" { sizes[i] = min(sizes[i], sizes[i + 1] * 0.86) } // un long nom de ville reste plus grand, comme sur le site
        func under(_ top: CGFloat) -> [Line] { set(texts, sizes.map { min($0, top) }, wide, accents) }
        var lines = under(cap)
        if let budget, height(lines) > budget { // un plafond commun : les lignes longues restent calées
            var lo: CGFloat = 8, hi = cap
            for _ in 0..<30 { let mid = (lo + hi) / 2; if height(under(mid)) > budget { hi = mid } else { lo = mid } }
            lines = under(lo)
        }
        var ink: CGFloat = 0, full: CGFloat = 1
        for (line, k) in zip(lines, wide) {
            ink += line.size * line.size * k
            if !articles.contains(line.text) { full = min(full, line.size * k / width) }
        }
        return (lines, ink * full * full)
    }
    /// Où commence la première lettre accentuée d'une ligne, pour une taille de 1.
    private static func accent(_ text: String, _ measure: (String) -> CGFloat) -> CGFloat? {
        guard let i = text.firstIndex(where: { hasAccent(String($0)) }) else { return nil }
        return measure(String(text[...i])) - measure(String(text[i]))
    }
    /// Les lignes à leur taille. Un accent est libre s'il commence après la fin de la ligne du dessus, titre calé à gauche ou centré, avec un peu de jour.
    private static func set(_ texts: [String], _ sizes: [CGFloat], _ wide: [CGFloat], _ accents: [CGFloat?]) -> [Line] {
        texts.indices.map { n in
            guard n > 0, let accent = accents[n] else { return (texts[n], sizes[n], false) }
            let above = sizes[n - 1] * wide[n - 1], own = sizes[n] * wide[n], start = sizes[n] * (accent - 0.1)
            return (texts[n], sizes[n], start > max(above, (own + above) / 2))
        }
    }
    private static let articles: Set<String> = ["LE", "LA", "LES", "THE", "L’", "UN", "UNE"]

    /// Toutes les façons de faire `n` lignes.
    private static func cuts(_ words: ArraySlice<String>, _ n: Int) -> [[String]] {
        guard n > 1 else { return [[words.joined(separator: " ")]] }
        return (1...(words.count - n + 1)).flatMap { first in
            cuts(words.dropFirst(first), n - 1).map { [words.prefix(first).joined(separator: " ")] + $0 }
        }
    }

    // MARK: Le titre qui passe à la ligne

    /// Une seule taille, des lignes équilibrées. Un mot trop long réduit tout le titre. Au-delà de `most` lignes, la taille descend jusqu'à `floor`,
    /// puis le titre prend les lignes qu'il lui faut : jamais de points de suspension.
    static func flow(_ text: String, width: CGFloat, size: CGFloat, most: Int = .max, floor: CGFloat = 0.7, measure: (String) -> CGFloat) -> [Line] {
        let rows = words(text), longest = rows.joined().map(measure).max() ?? 0
        guard width > 0, size > 0, longest > 0 else { return [] }
        func wrap(_ size: CGFloat, _ width: CGFloat) -> [String] { rows.flatMap { fill($0, width / size, measure) } }
        let start = min(size, width / longest)
        var s = start, texts = wrap(s, width)
        while texts.count > most, s > start * floor { s = max(start * floor, s - start * 0.05); texts = wrap(s, width) }
        // La plus petite largeur qui garde le même nombre de lignes.
        var lo = longest * s, hi = width
        if texts.count > 1 {
            for _ in 0..<10 { let mid = (lo + hi) / 2; if wrap(s, mid).count > texts.count { lo = mid } else { hi = mid } }
            texts = wrap(s, hi)
        }
        return texts.map { ($0, s, false) }
    }
    private static func fill(_ words: [String], _ room: CGFloat, _ measure: (String) -> CGFloat) -> [String] {
        var rows: [String] = []
        for word in words {
            if let last = rows.last, measure(last + " " + word) <= room * 1.0001 { rows[rows.count - 1] = last + " " + word } else { rows.append(word) }
        }
        return rows
    }

    // MARK: Les hauteurs

    /// Où poser chaque ligne, depuis le haut. `gap` : le jour entre deux lignes. `roof: false`, l'étiquette : le premier accent dépasse dans la marge du papier,
    /// et une ligne accentuée ne s'écarte que de `step`. `tight: false` : sans marge au-dessus, mais l'accent garde son jour entre deux lignes.
    /// `even` : un titre d'une seule taille sur trois lignes ou plus prend partout son plus grand interligne. Sinon l'accent d'une ligne écarte
    /// celle-là seule, et le titre semble troué (« CAFÉS / VISITÉS / SUR 38 »).
    static func baselines(_ lines: [Line], gap: CGFloat = PosterCut.gap, roof: Bool = true, even: Bool = false, tight: Bool? = nil) -> [CGFloat] {
        let tight = tight ?? !roof
        var y: CGFloat = 0, foot: CGFloat = 0
        let set = lines.enumerated().map { n, line -> CGFloat in
            let accent = hasAccent(line.text) && !(n > 0 && line.clear)
            if n == 0 { y = (cap + (accent && roof ? lift : 0)) * line.size }
            else { y += foot + max(gap + (cap + (accent && !tight ? rise : 0)) * line.size, accent ? step * line.size : 0) }
            foot = drop(line.text) * line.size
            return y
        }
        guard even, set.count > 2, let size = lines.first?.size, lines.allSatisfy({ $0.size == size }), let step = zip(set.dropFirst(), set).map({ $0 - $1 }).max() else { return set }
        return set.indices.map { set[0] + CGFloat($0) * step }
    }
    static func height(_ lines: [Line], gap: CGFloat = PosterCut.gap, roof: Bool = true, even: Bool = false, tight: Bool? = nil) -> CGFloat {
        guard let last = lines.last, let y = baselines(lines, gap: gap, roof: roof, even: even, tight: tight).last else { return 0 }
        return y + (roof ? drop(last.text) * last.size : 0)
    }
    /// Un accent au-dessus d'une capitale. La cédille est dessous : elle ne compte pas.
    static func hasAccent(_ text: String) -> Bool { text.decomposedStringWithCanonicalMapping.unicodeScalars.contains { (0x300...0x36F).contains($0.value) && $0.value != 0x327 } }
    private static func drop(_ text: String) -> CGFloat { text.contains("Ç") ? cedilla : text.contains(where: { ",;()".contains($0) }) ? comma : 0 }

    // MARK: Les mots

    /// Les mots en capitales, par ligne écrite. Un signe seul ne passe jamais à la ligne.
    static func words(_ text: String) -> [[String]] {
        let bound = ["?", "!", ":", ";", "»"].reduce(text.uppercased(with: Locale(identifier: "fr"))) { $0.replacingOccurrences(of: " \($1)", with: "\u{00A0}\($1)") }
        return bound.replacingOccurrences(of: "« ", with: "«\u{00A0}").split { $0 == "\n" || $0 == peer }.map { $0.split(separator: " ").map(String.init) }.filter { !$0.isEmpty }
    }
    /// Ce que VoiceOver lit : la phrase, sans la coupe. Un nom coupé après son trait d'union se recolle.
    static func spoken(_ text: String) -> String { text.replacingOccurrences(of: "-\n", with: "-").replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: String(peer), with: " ") }
}
