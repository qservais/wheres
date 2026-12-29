// La barre et le grain, sans simulateur. Les nombres attendus sortent de la maquette qui fait foi (metrics() et drawDock() de dock.js). Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,DesignTokens}.swift ios/tests/dock-test.swift -o /tmp/dock && /tmp/dock
import Foundation

@main struct Check {
    static func near(_ a: CGFloat, _ b: Double, _ why: String) { precondition(abs(Double(a) - b) < 0.002, "\(why) : \(a), attendu \(b)") }

    static func main() {
        // Écran, indicateur d'accueil : largeur, tampon, case, pied, réserve depuis le bord, milieux des places 0 à 4 puis 1,25 et 3,5.
        let sizes: [(CGFloat, Bool, Double, Double, Double, Double, Double, [Double])] = [
            (320, true, 296, 48, 57, 22, 102, [-113.5, -56.5, 0, 56.5, 113.5, -42.375, 85]),
            (375, false, 351, 56, 68.75, 12, 92, [-135.125, -66.375, 0, 66.375, 135.125, -49.781, 100.75]),
            (375, true, 351, 56, 68.75, 22, 102, [-135.125, -66.375, 0, 66.375, 135.125, -49.781, 100.75]),
            (393, true, 369, 56, 73.25, 22, 102, [-141.875, -68.625, 0, 68.625, 141.875, -51.469, 105.25]),
            (440, true, 416, 56, 85, 22, 102, [-159.5, -74.5, 0, 74.5, 159.5, -55.875, 117]),
            (1024, true, 416, 56, 85, 22, 102, [-159.5, -74.5, 0, 74.5, 159.5, -55.875, 117]),
        ]
        for (screen, home, width, stamp, cell, foot, room, xs) in sizes {
            let m = DockMetrics(screen: screen, home: home), at = "écran \(screen)"
            near(m.width, width, at); near(m.stamp, stamp, at); near(m.cell, cell, at); near(m.foot, foot, at); near(m.room(safeBottom: 0), room, at)
            for (slot, x) in zip([0, 1, 2, 3, 4, 1.25, 3.5], xs) { near(m.x(slot: slot), x, "\(at), place \(slot)") }
            for slot in 0...4 { precondition(m.nearest(to: m.x(slot: Double(slot))) == slot && abs(m.under(m.x(slot: Double(slot))) - Double(slot)) < 1e-9) }
            precondition(m.nearest(to: -9999) == 0 && m.nearest(to: 9999) == 4 && m.under(9999) == 4, "le doigt sort de la barre")
        }
        let m = DockMetrics(screen: 393, home: true)
        near(m.room(safeBottom: 34), 68, "au-dessus de l'indicateur"); near(DockMetrics(screen: 375, home: false).room(safeBottom: 0), 92, "iPhone à bouton")
        precondition(m.nearest(to: 5) == 2, "lâché sur le tampon : aucun onglet")
        precondition(abs(m.under(m.x(slot: 0.4)) - 0.08) < 1e-9 && abs(m.under(m.x(slot: 0.6)) - 0.92) < 1e-9, "aimantée : un cinquième vers le doigt")
        for (screen, degrees) in [(375, 323.0), (393, 339), (440, 381)] { // depuis un onglet du bord
            let roll = DockMetrics(screen: CGFloat(screen), home: true).pose(Fold(p: 0), slot: 4).roll * 180 / .pi
            precondition(abs(roll - degrees) < 1, "\(screen) : le grain roule de \(roll)°")
        }

        // Image par image : écran, p, place, appui ; puis capsule (l, h), descente, pastille (x, l, h), tampon (échelle, y), semelle.
        let frames: [(CGFloat, Double, Double, Double, [Double])] = [
            (393, 0, 0, 0, [369, 60, 0, -141.875, 73.25, 48, 1, -10, 3]),
            (393, 0.1, 0.5, 0, [362.022, 59.739, 0.13, -102.962, 89.899, 44.16, 0.964, -8.203, 2.5]),
            (393, 0.25, 0, 0, [309.685, 57.783, 1.109, -115.659, 68.584, 48, 0.911, -4.725, 1.75]),
            (393, 0.5, 0, 0, [222.457, 54.522, 2.739, -77.106, 61.723, 48, 0.821, 1.072, 0.5]),
            (393, 0.75, 0, 1, [135.228, 51.261, 4.37, -38.553, 54.861, 48, 0.786, 6.37, 0]),
            (375, 0.4, 3.3, 0.5, [245.609, 55.826, 2.087, 56.739, 68.576, 45.487, 0.857, -0.246, 0.665]),
            (440, 0.6, 4, 0, [208, 53.217, 3.391, 69.348, 64.087, 48, 0.786, 3.391, 0]),
            (320, 0.15, 1, 1, [277.13, 59.087, 0.457, -52.201, 56.315, 48, 0.979, -5.043, 0.742]),
            (393, 1, 4, 0, [48, 48, 6, 0, 48, 48, 0.786, 6, 0]),
        ]
        for (screen, p, slot, press, want) in frames {
            let o = DockMetrics(screen: screen, home: true).pose(Fold(p: p), slot: slot, press: press)
            for (a, b) in zip([o.bar.width, o.bar.height, o.sink, o.pillX, o.pill.width, o.pill.height, o.stamp, o.stampY, o.sole], want) { near(a, b, "écran \(screen), p \(p), place \(slot)") }
        }
        precondition((0...4).allSatisfy { DockMetrics.pull(Double($0)) < 1e-9 } && DockMetrics.pull(1.5) > 0.239, "posée, la pastille n'est pas étirée")

        // Réversible et sans saut : une image ne dépend que de p, et deux p voisins donnent deux images voisines.
        var last = m.pose(Fold(p: 0), slot: 0)
        for i in 1...1000 {
            let now = m.pose(Fold(p: Double(i) / 1000), slot: 0)
            precondition(abs(now.bar.width - last.bar.width) < 0.5 && abs(now.pillX - last.pillX) < 0.5 && abs(now.stampY - last.stampY) < 0.1 && now.bar.width <= last.bar.width, "saut à \(i)")
            last = now
        }
        for p in [-0.02, 1.03] { let f = Fold(p: p); precondition([f.drop, f.out, f.into, f.close, f.dive].allSatisfy { (0...1).contains($0) }, "le ressort dépasse, pas les pièces") }
        // La pastille passe au-dessus du tampon à p = 0,15 : ils ne se touchent encore sur aucun écran, d'aucun onglet.
        for screen in [320, 375, 393, 440] {
            for slot in [0.0, 1, 3, 4] {
                let o = DockMetrics(screen: CGFloat(screen), home: true), f = o.pose(Fold(p: 0.15), slot: slot)
                precondition(abs(f.pillX) - f.pill.width / 2 > o.stamp * f.stamp / 2, "écran \(screen), place \(slot) : l'échange des calques se verrait")
            }
        }

        // Les trois dessins (-WCBarre). A est celui des nombres ci-dessus : le choisir ne change rien.
        precondition(DockMetrics(screen: 393, home: true, style: .a) == m && m.wide == m.width && m.tall == DockMetrics.height && m.peak == DockMetrics.rise)
        for screen in [320, 375, 393, 440] as [CGFloat] {
            for home in [true, false] {
                let a = DockMetrics(screen: screen, home: home), at = "écran \(screen)"
                for style in DockMetrics.Style.allCases {
                    let o = DockMetrics(screen: screen, home: home, style: style), open = o.pose(Fold(p: 0), slot: 3), shut = o.pose(Fold(p: 1), slot: 3)
                    // La même réserve, le même pied, le même grain : passer de l'un à l'autre ne déplace aucun écran.
                    precondition(o.room(safeBottom: 0) == a.room(safeBottom: 0) && o.foot == a.foot && o.wide == a.wide, "\(at), \(style) : la réserve change")
                    near(open.sink + open.bar.height / 2, 30, "\(at), \(style) : le pied de la capsule"); near(shut.sink + shut.bar.height / 2, 30, "\(at), \(style) : le pied du grain")
                    precondition(shut.bar == CGSize(width: 48, height: 48) && shut.pill == shut.bar && shut.pillX == 0 && shut.pillY == 0, "\(at), \(style) : replié, c'est le grain")
                    // Des cibles de 44 au moins, et une pastille qui tient dans la capsule avec sa marge.
                    precondition(o.cell >= 44 && DockMetrics.height >= 44 && o.width <= o.wide, "\(at), \(style) : cible trop petite")
                    precondition(open.pill.width <= o.cell && abs(open.pillY) + open.pill.height / 2 <= o.tall / 2 - DockMetrics.inset + 0.001, "\(at), \(style) : la pastille sort de la capsule")
                    // Le sommet du tampon : sous la réserve de fin de page, et le même à 3 points près d'un dessin à l'autre.
                    near(o.crest, Double(o.foot + 30 - open.stampY + o.stamp / 2 + 3), "\(at), \(style) : le sommet")
                    precondition(o.crest < o.room(safeBottom: 0) - 6 && abs(o.crest - a.crest) <= 3, "\(at), \(style) : le tampon dépasse la réserve")
                    // Le tampon dépasse la capsule par le haut, et sa semelle reste dedans.
                    precondition(open.stampY - o.stamp / 2 < open.sink - open.bar.height / 2 - 3.9 && open.stampY + o.stamp / 2 + open.sole <= 30 - 2, "\(at), \(style) : le tampon")
                    for slot in [0.0, 1, 3, 4] { // l'échange des calques, comme en A
                        let f = o.pose(Fold(p: 0.15), slot: slot)
                        precondition(abs(f.pillX) - f.pill.width / 2 > o.stamp * f.stamp / 2, "\(at), \(style), place \(slot) : l'échange des calques se verrait")
                    }
                    var before = open // sans saut, dans les trois
                    for i in 1...1000 {
                        let now = o.pose(Fold(p: Double(i) / 1000), slot: 3)
                        precondition(abs(now.pill.height - before.pill.height) < 0.1 && abs(now.pillY - before.pillY) < 0.1 && abs(now.sink - before.sink) < 0.1, "\(at), \(style) : saut à \(i)")
                        before = now
                    }
                }
            }
        }
        near(m.crest, 93, "le sommet du tampon, avec indicateur"); near(DockMetrics(screen: 375, home: false).crest, 83, "iPhone à bouton")
        let b = DockMetrics(screen: 375, home: true, style: .b), c = DockMetrics(screen: 393, home: true, style: .c)
        precondition(b.rest == CGSize(width: 46, height: 30) && b.pose(Fold(p: 0), slot: 3).pillY == -9 && b.cell == 68.75, "B : la pastille n'entoure que le picto")
        precondition(c.width == 369 && c.cell == 73.25 && c.tall == 52 && c.rest == CGSize(width: 40, height: 40) && c.wide == 369, "C : plus basse, à 12 des côtés comme A et B")
        near(c.pose(Fold(p: 0), slot: 0).stampY, -7, "C : le tampon"); near(c.x(slot: 0), -141.875, "C : Accueil"); near(c.x(slot: 3), 68.625, "C : Passeport")

        // Les jetons partagés disent la même chose que ce calcul, qui se compile sans eux.
        precondition(DockMetrics(screen: 1024, home: true).width == DesignTokens.dockMax && DockMetrics.height == DesignTokens.tabbarH && DockMetrics.grain == DesignTokens.grain)
        precondition(m.stamp == DesignTokens.stamp && DockMetrics.rise == DesignTokens.stampRise && DockMetrics.sole == DesignTokens.sole)
        precondition(m.foot == DesignTokens.dockFoot && DockMetrics(screen: 375, home: false).foot == DesignTokens.dockFootPlain && m.room(safeBottom: 0) == m.foot + DockMetrics.height + DesignTokens.dockAir)

        // Qui occupe la barre : le dernier écran arrivé ; celui d'avant revient, même après un geste de retour annulé.
        var seats = Seats<String, [String]>()
        seats.set(["Enregistrer"], "home", "a"); seats.set(["Publier"], "home", "b"); seats.set(["Un instant"], "home", "a")
        precondition(seats.top("home") == ["Publier"] && seats.top("map") == nil, "un écran du dessous qui change ne prend pas la barre")
        seats.clear("home", "a"); precondition(seats.top("home") == ["Publier"])
        seats.set(["Enregistrer"], "home", "a"); seats.clear("home", "a"); precondition(seats.top("home") == ["Publier"], "retour annulé")
        seats.set(["Enregistrer"], "home", "a"); seats.clear("home", "b"); precondition(seats.top("home") == ["Enregistrer"])
        seats.clear("home", "a"); seats.clear("home", "a"); precondition(seats.top("home") == nil)
        print("barre et grain : ok")
    }
}
