// Le grand titre calé en largeur : aucun mot coupé, largeur tenue, accents à leur place, sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/PosterCut.swift ios/tests/affiche-test.swift -o /tmp/affiche && /tmp/affiche
import Foundation

@main struct Check {
    /// Les chasses de Bowlby One (Widget/BowlbyOne-Regular.ttf), pour une taille de 1.
    static let chasse: [Character: CGFloat] = [
        "A": 0.80, "B": 0.77, "C": 0.76, "D": 0.80, "E": 0.64, "F": 0.62, "G": 0.82, "H": 0.81, "I": 0.41, "J": 0.68, "K": 0.80, "L": 0.62, "M": 1.07,
        "N": 0.84, "O": 0.80, "P": 0.75, "Q": 0.80, "R": 0.76, "S": 0.72, "T": 0.64, "U": 0.79, "V": 0.76, "W": 1.04, "X": 0.78, "Y": 0.74, "Z": 0.68,
        "0": 0.71, "1": 0.77, "2": 0.71, "3": 0.71, "4": 0.70, "5": 0.72, "6": 0.71, "7": 0.71, "8": 0.71, "9": 0.71,
        "’": 0.35, "-": 0.42, ".": 0.38, ",": 0.36, "?": 0.55, "!": 0.39, "/": 0.39, "&": 0.89, "·": 0.39, " ": 0.35, "\u{00A0}": 0.35,
    ]
    static func measure(_ s: String) -> CGFloat { s.reduce(0) { $0 + (chasse[Character(String($1).folding(options: .diacriticInsensitive, locale: nil))] ?? 0.8) } }

    static let noms = ["Grain", "MUR", "Mapa", "Le Péristyle", "La Caféière", "8grams Store", "Get Your Mug", "The Coffee Liège", "Utamu Coffee n’ Pastries",
                       "Constantin Café Cathédrale", "Trouve ton prochain café préféré.", "Où es-tu ?", "L’Épicerie du Quai", "Français", "Anticonstitutionnellement"]

    static func main() {
        tenue(); coupe(); budget(); accents(); libre(); retour(); passage()
        print("affiche : ok")
    }

    /// Les mots rendus sont ceux du texte, dans l'ordre et entiers.
    static func entiers(_ lines: [PosterCut.Line], _ text: String) -> Bool {
        lines.flatMap { $0.text.split(separator: " ").map(String.init) } == PosterCut.words(text).flatMap { $0 }
    }

    static func tenue() {
        for ville in ["Namur", "Maastricht", "Port-Exemple", "Villefranche-sur-Saône"] { // la ville reste plus grande que « Escale à »
            let l = PosterCut.lines("Escale à\n\(ville)", width: 240, budget: nil, cap: 48, measure: measure)
            precondition(l.count == 2 && l[0].size <= l[1].size * 0.86 + 0.01, "escale : \(ville)")
        }
        for nom in noms { for width: CGFloat in [120, 288, 343, 361, 408] { for budget: CGFloat? in [nil, 92, 126] { for count in [1...1, 1...2, 1...3, 2...3] {
            let lines = PosterCut.lines(nom, width: width, budget: budget, cap: 104, lines: count, measure: measure)
            precondition(entiers(lines, nom), "un mot est coupé ou perdu : \(nom)")
            precondition(lines.allSatisfy { $0.size > 0 && $0.size <= 104 && $0.size * measure($0.text) <= width + 0.01 }, "\(nom) dépasse \(width)")
            precondition(lines.count <= count.upperBound && lines.count >= min(count.lowerBound, PosterCut.words(nom)[0].count), "nombre de lignes : \(nom)")
            if let budget, lines.allSatisfy({ $0.size > 8.1 }) { precondition(PosterCut.height(lines) <= budget + 0.01, "\(nom) dépasse sa hauteur") }
            if budget == nil { precondition(lines.contains { $0.size == 104 || abs($0.size * measure($0.text) - width) < 0.01 }, "\(nom) ne touche pas les marges") }
        } } } }
        precondition(PosterCut.lines("  ", width: 361, budget: nil, cap: 104, measure: measure).isEmpty && PosterCut.lines("Grain", width: 0, budget: nil, cap: 104, measure: measure).isEmpty)
    }

    static func texte(_ nom: String, _ budget: CGFloat? = 126, width: CGFloat = 361) -> [String] { PosterCut.lines(nom, width: width, budget: budget, cap: 104, measure: measure).map(\.text) }

    static func coupe() {
        precondition(texte("Grain") == ["GRAIN"] && texte("The Coffee Liège") == ["THE", "COFFEE LIÈGE"], "la même coupe que la maquette")
        precondition(texte("Où es-tu ?").allSatisfy { $0 != "?" }, "un signe seul ne passe pas à la ligne")
        // L'article seul reste sous ce qu'il annonce.
        let deux = PosterCut.lines("Le Péristyle", width: 361, budget: nil, cap: 104, lines: 2...2, measure: measure)
        precondition(deux.map(\.text) == ["LE", "PÉRISTYLE"] && abs(deux[0].size - deux[1].size * 0.8) < 0.01)
    }

    static func budget() {
        let libre = PosterCut.lines("Trouve ton\nprochain\ncafé préféré.", width: 361, budget: nil, cap: 104, measure: measure)
        let serre = PosterCut.lines("Trouve ton\nprochain\ncafé préféré.", width: 361, budget: 140, cap: 104, measure: measure)
        precondition(PosterCut.height(libre) > 140 && PosterCut.height(serre) <= 140.01)
        let top = serre.map(\.size).max() ?? 0
        precondition(zip(libre, serre).allSatisfy { abs($1.size - min($0.size, top)) < 0.01 }, "un plafond commun : la ligne déjà plus petite reste calée")
    }

    static func accents() {
        precondition(PosterCut.hasAccent("CAFÉ") && PosterCut.hasAccent("NOËL") && !PosterCut.hasAccent("FRANÇAIS") && !PosterCut.hasAccent("GRAIN"))
        for size: CGFloat in [20, 60, 104] {
            // L'encre d'un É monte à 1,102 fois la taille ; celle d'une cédille descend à 0,261.
            let e = PosterCut.baselines([("GRAIN", size, false), ("ÉTÉ", size, false)])
            precondition(e[1] - e[0] >= 1.2 * size - 0.01 && e[1] - 1.102 * size > e[0] + 0.034 * size, "l'accent touche la ligne du dessus")
            // Et elle garde un vrai jour, quelle que soit la taille : l'accent ne se lit pas comme une cédille.
            precondition(e[1] - 1.102 * size - e[0] >= min(PosterCut.gap, 0.098 * size) - 0.01, "l'accent se colle à la ligne du dessus")
            precondition(PosterCut.baselines([("ÉTÉ", size, false)])[0] == (PosterCut.cap + PosterCut.lift) * size, "le haut d'un écran a bougé")
            let c = PosterCut.baselines([("ÇA", size, false), ("ÉTÉ", size, false)])
            precondition(c[1] - 1.102 * size > c[0] + 0.261 * size, "la cédille touche l'accent")
            let v = PosterCut.baselines([("CHAQUE,", size, false), ("PAGE", size, false)])
            precondition(v[1] - 0.767 * size > v[0] + 0.122 * size, "la virgule touche la ligne du dessous")
            precondition(PosterCut.height([("ÉTÉ", size, false)]) > PosterCut.height([("ETE", size, false)]) && PosterCut.height([("ÉTÉ", size, false)], roof: false) == PosterCut.height([("ETE", size, false)]))
            // L'étiquette : un accent à la deuxième ligne tient sans l'écarter de plus de 1,2.
            let n = PosterCut.baselines([("CONSTANTIN", size, false), ("CATHÉDRALE", size, false)], gap: 0.36 * size, roof: false)
            precondition(abs(n[1] - n[0] - 1.2 * size) < 0.01, "l'étiquette s'ouvre trop")
            let nom = PosterCut.baselines([("LE CONFLUENT", size, false), ("INVENTÉ", size, false)], roof: false, tight: false)
            precondition(nom[0] == PosterCut.cap * size && nom[1] - 1.102 * size - nom[0] >= PosterCut.gap - 0.01, "l'accent d'un nom touche la ligne du dessus")
            // Très grand texte, une seule taille sur trois lignes : le même pas partout, celui de la ligne accentuée. Deux lignes, ou des tailles
            // différentes : rien ne change.
            let trois: [PosterCut.Line] = [("CAFÉS", size, false), ("VISITÉS", size, false), ("SUR 38", size, false)]
            let libre = PosterCut.baselines(trois), egal = PosterCut.baselines(trois, even: true)
            precondition(libre[2] - libre[1] < libre[1] - libre[0] && abs((egal[2] - egal[1]) - (egal[1] - egal[0])) < 0.01 && egal[0] == libre[0] && egal[1] == libre[1], "l'interligne n'est pas égal")
            precondition(PosterCut.height(trois, even: true) > PosterCut.height(trois) && PosterCut.baselines(Array(trois.prefix(2)), even: true) == PosterCut.baselines(Array(trois.prefix(2))))
            precondition(PosterCut.baselines([("CAFÉS", size, false), ("VISITÉS", size * 0.8, false), ("SUR 38", size, false)], even: true) == PosterCut.baselines([("CAFÉS", size, false), ("VISITÉS", size * 0.8, false), ("SUR 38", size, false)]))
        }
    }

    /// « The / Coffee Liège » : l'accent est loin à droite de « The », les deux lignes se rapprochent. « Le / Péristyle » : il est au-dessus, elles s'écartent.
    static func libre() {
        let the = PosterCut.lines("The Coffee Liège", width: 361, budget: 126, cap: 104, measure: measure), y = PosterCut.baselines(the)
        precondition(the.map(\.clear) == [false, true] && abs(y[1] - y[0] - PosterCut.gap - PosterCut.cap * the[1].size) < 0.01, "un accent libre écarte encore les lignes")
        precondition(PosterCut.height(the) < PosterCut.height(the.map { ($0.text, $0.size, false) }))
        let le = PosterCut.lines("Le Péristyle", width: 361, budget: nil, cap: 104, lines: 2...2, measure: measure)
        precondition(le.allSatisfy { !$0.clear }, "l'accent toucherait l'article")
        // Jamais libre sous une ligne qui va jusqu'à lui.
        for nom in noms { for width: CGFloat in [120, 288, 361] {
            let lines = PosterCut.lines(nom, width: width, budget: 126, cap: 104, measure: measure)
            for (above, line) in zip(lines, lines.dropFirst()) where line.clear {
                let i = line.text.firstIndex { PosterCut.hasAccent(String($0)) }!
                precondition(measure(String(line.text[..<i])) * line.size > measure(above.text) * above.size, "\(nom) : l'accent touche la ligne du dessus")
            }
        } }
    }

    static func retour() {
        precondition(texte("Trouve ton\nprochain\ncafé préféré.", nil) == ["TROUVE TON", "PROCHAIN", "CAFÉ PRÉFÉRÉ."], "la coupe écrite est gardée")
        // Deux noms de même rang : une seule taille, celle du plus long. Sinon, chacun la sienne.
        let rang = { (saut: String) in PosterCut.lines("Pierreuse\(saut)Sainte-Marguerite", width: 140, budget: nil, cap: 20, measure: measure) }
        let pairs = rang(String(PosterCut.peer)), libres = rang("\n")
        precondition(pairs.map(\.text) == ["PIERREUSE", "SAINTE-MARGUERITE"] && pairs[0].size == pairs[1].size && pairs[1].size == libres[1].size && libres[0].size > libres[1].size)
        precondition(PosterCut.spoken("Pierreuse\(PosterCut.peer)Sainte-Marguerite") == "Pierreuse Sainte-Marguerite")
        precondition(PosterCut.spoken("Noé-\nfictif") == "Noé-fictif" && PosterCut.spoken("Une page\nde plus.") == "Une page de plus.")
    }

    /// Une seule taille : l'étiquette d'un nom et le très grand texte.
    static func passage() {
        for nom in noms { for width: CGFloat in [80, 117, 200, 361] { for size: CGFloat in [21, 44, 60] { for most in [2, Int.max] {
            let lines = PosterCut.flow(nom, width: width, size: size, most: most, measure: measure)
            precondition(entiers(lines, nom) && Set(lines.map(\.size)).count == 1 && lines[0].size <= size, "\(nom)")
            precondition(lines.allSatisfy { $0.size * measure($0.text) <= width * 1.001 }, "\(nom) dépasse \(width)")
        } } } }
        precondition(PosterCut.flow("MUR Coffee and Cycling", width: 200, size: 21, most: 2, measure: measure).map(\.text) == ["MUR COFFEE", "AND CYCLING"], "deux lignes équilibrées")
        precondition(PosterCut.flow("Trouve ton\nprochain", width: 900, size: 40, measure: measure).count == 2)
    }
}
