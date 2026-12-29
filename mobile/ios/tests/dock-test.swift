// La barre et le grain, sans simulateur : quatre mots sur le papier, la pastille autour du seul picto ouvert, le tampon au milieu. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,DesignTokens}.swift ios/tests/dock-test.swift -o /tmp/dock && /tmp/dock
import Foundation

@main struct Check {
    static func near(_ a: CGFloat, _ b: Double, _ why: String) { precondition(abs(Double(a) - b) < 0.002, "\(why) : \(a), attendu \(b)") }

    static func main() {
        // Écran, indicateur d'accueil : largeur, tampon, case, pied, réserve depuis le bord, milieux des places 0 à 4 puis 1,25 et 3,5.
        let sizes: [(CGFloat, Bool, Double, Double, Double, Double, Double, [Double])] = [
            (320, true, 296, 48, 56, 22, 102, [-114, -58, 0, 58, 114, -43.5, 86]),
            (375, false, 351, 56, 67.75, 12, 92, [-135.625, -67.875, 0, 67.875, 135.625, -50.906, 101.75]),
            (375, true, 351, 56, 67.75, 22, 102, [-135.625, -67.875, 0, 67.875, 135.625, -50.906, 101.75]),
            (393, true, 369, 56, 72.25, 22, 102, [-142.375, -70.125, 0, 70.125, 142.375, -52.594, 106.25]),
            (402, true, 378, 56, 74.5, 22, 102, [-145.75, -71.25, 0, 71.25, 145.75, -53.438, 108.5]),
            (440, true, 416, 56, 84, 22, 102, [-160, -76, 0, 76, 160, -57, 118]),
            (1024, true, 416, 56, 84, 22, 102, [-160, -76, 0, 76, 160, -57, 118]),
        ]
        for (screen, home, width, stamp, cell, foot, room, xs) in sizes {
            let m = DockMetrics(screen: screen, home: home), at = "écran \(screen)"
            near(m.width, width, at); near(m.stamp, stamp, at); near(m.cell, cell, at); near(m.foot, foot, at); near(m.room(safeBottom: 0), room, at)
            for (slot, x) in zip([0, 1, 2, 3, 4, 1.25, 3.5], xs) { near(m.x(slot: slot), x, "\(at), place \(slot)") }
            for slot in 0...4 { precondition(m.nearest(to: m.x(slot: Double(slot))) == slot && abs(m.under(m.x(slot: Double(slot))) - Double(slot)) < 1e-9) }
            precondition(m.nearest(to: -9999) == 0 && m.nearest(to: 9999) == 4 && m.under(9999) == 4, "le doigt sort de la barre")
            // L'équilibre autour du tampon : du milieu d'une case au bout de la capsule, et du milieu de sa voisine au bord du tampon, la même distance.
            near(m.width / 2 + m.x(slot: 0), Double(m.x(slot: 3) - m.stamp / 2), "\(at) : les cases ne sont pas à égale distance du bord et du tampon")
            near(m.x(slot: 4) - m.x(slot: 3), Double(m.cell), at); near(m.x(slot: 1), Double(-m.x(slot: 3)), "\(at) : symétrique")
        }
        let m = DockMetrics(screen: 393, home: true)
        near(m.room(safeBottom: 34), 68, "au-dessus de l'indicateur"); near(DockMetrics(screen: 375, home: false).room(safeBottom: 0), 92, "iPhone à bouton")
        precondition(m.nearest(to: 5) == 2, "lâché sur le tampon : aucun onglet")
        precondition(abs(m.under(m.x(slot: 0.4)) - 0.08) < 1e-9 && abs(m.under(m.x(slot: 0.6)) - 0.92) < 1e-9, "aimantée : un cinquième vers le doigt")
        for (screen, degrees) in [(375, 324.0), (393, 340), (402, 348), (440, 382)] { // depuis un onglet du bord
            let roll = DockMetrics(screen: CGFloat(screen), home: true).pose(Fold(p: 0), slot: 4).roll * 180 / .pi
            precondition(abs(roll - degrees) < 1, "\(screen) : le grain roule de \(roll)°")
        }

        // Image par image : écran, p, place, appui ; puis capsule (l, h), descente, pastille (x, y, l, h), tampon (échelle, y), semelle.
        let frames: [(CGFloat, Double, Double, Double, [Double])] = [
            (393, 0, 0, 0, [369, 60, 0, -142.375, -9, 46, 30, 1, -10, 3]),
            (393, 0.1, 0.5, 0, [362.022, 59.739, 0.13, -103.94, -5.4, 56.843, 27.96, 0.964, -8.203, 2.5]),
            (393, 0.25, 0, 0, [309.685, 57.783, 1.109, -116.067, 0, 46.37, 33.326, 0.911, -4.725, 1.75]),
            (393, 0.5, 0, 0, [222.457, 54.522, 2.739, -77.378, 0, 46.913, 38.217, 0.821, 1.072, 0.5]),
            (393, 0.75, 0, 1, [135.228, 51.261, 4.37, -38.689, 0, 47.457, 43.109, 0.786, 6.37, 0]),
            (375, 0.4, 3.3, 0.5, [245.609, 55.826, 2.087, 57.522, 0, 51.408, 34.362, 0.857, -0.246, 0.665]),
            (440, 0.6, 4, 0, [208, 53.217, 3.391, 69.565, 0, 47.13, 40.174, 0.786, 3.391, 0]),
            (320, 0.15, 1, 1, [277.13, 59.087, 0.457, -53.587, -3.15, 46.152, 31.37, 0.979, -5.043, 0.742]),
            (402, 0.12, 3, 0, [363.652, 59.478, 0.261, 68.152, -4.5, 46.087, 30.783, 0.957, -7.739, 2.4]),
            (393, 1, 4, 0, [48, 48, 6, 0, 0, 48, 48, 0.786, 6, 0]),
        ]
        for (screen, p, slot, press, want) in frames {
            let o = DockMetrics(screen: screen, home: true).pose(Fold(p: p), slot: slot, press: press)
            for (a, b) in zip([o.bar.width, o.bar.height, o.sink, o.pillX, o.pillY, o.pill.width, o.pill.height, o.stamp, o.stampY, o.sole], want) { near(a, b, "écran \(screen), p \(p), place \(slot)") }
        }
        precondition((0...4).allSatisfy { DockMetrics.pull(Double($0)) < 1e-9 } && DockMetrics.pull(1.5) > 0.239, "posée, la pastille n'est pas étirée")

        // Réversible et sans saut : une image ne dépend que de p, et deux p voisins donnent deux images voisines. La pastille ne fait que grandir
        // jusqu'au grain, jamais elle ne s'écrase ; elle reste dans la capsule, qui ne fait que se refermer.
        for p in [-0.02, 1.03] { let f = Fold(p: p); precondition([f.drop, f.out, f.into, f.close, f.dive].allSatisfy { (0...1).contains($0) }, "le ressort dépasse, pas les pièces") }
        for screen in [320, 375, 393, 402, 440] as [CGFloat] {
            for home in [true, false] {
                let o = DockMetrics(screen: screen, home: home), at = "écran \(screen)", open = o.pose(Fold(p: 0), slot: 3), shut = o.pose(Fold(p: 1), slot: 3)
                // Le pied ne bouge pas, et replié, c'est le grain : la pastille est devenue la capsule.
                near(open.sink + open.bar.height / 2, 30, "\(at) : le pied de la capsule"); near(shut.sink + shut.bar.height / 2, 30, "\(at) : le pied du grain")
                precondition(open.bar == CGSize(width: o.width, height: 60) && shut.bar == CGSize(width: 48, height: 48) && shut.pill == shut.bar && shut.pillX == 0 && shut.pillY == 0, "\(at) : replié, c'est le grain")
                // Des cibles de 44 au moins, et une pastille qui n'entoure que le picto de 24, dans sa case, à 6 du haut de la capsule.
                precondition(o.cell >= 44 && DockMetrics.height >= 44 && o.stamp >= 44 && DockMetrics.grain >= 44, "\(at) : cible trop petite")
                precondition(open.pill == o.rest && o.rest.height == 30 && o.rest.width >= 24 + 16 && o.rest.width <= o.cell, "\(at) : la pastille")
                near(open.pillY - open.pill.height / 2, Double(DockMetrics.inset - DockMetrics.height / 2), "\(at) : le sommet de la pastille")
                // Le sommet du tampon, sous la réserve de fin de page. Il dépasse la capsule par le haut, et sa semelle reste dedans.
                near(o.crest, Double(o.foot + 30 - open.stampY + o.stamp / 2 + 3), "\(at) : le sommet")
                precondition(o.crest < o.room(safeBottom: 0) - 6, "\(at) : le tampon dépasse la réserve")
                precondition(open.stampY - o.stamp / 2 < open.sink - open.bar.height / 2 - 3.9 && open.stampY + o.stamp / 2 + open.sole <= 30 - 2, "\(at) : le tampon")
                for slot in [0.0, 1, 3, 4] {
                    // La pastille passe au-dessus du tampon à p = 0,15 : ils ne se touchent encore sur aucun écran, d'aucun onglet.
                    let swap = o.pose(Fold(p: 0.15), slot: slot)
                    precondition(abs(swap.pillX) - swap.pill.width / 2 > o.stamp * swap.stamp / 2, "\(at), place \(slot) : l'échange des calques se verrait")
                    var last = o.pose(Fold(p: 0), slot: slot)
                    for i in 1...1000 {
                        let now = o.pose(Fold(p: Double(i) / 1000), slot: slot), why = "\(at), place \(slot) : saut à \(i)"
                        precondition(abs(now.bar.width - last.bar.width) < 0.5 && abs(now.pillX - last.pillX) < 0.5 && abs(now.stampY - last.stampY) < 0.1 && now.bar.width <= last.bar.width, why)
                        precondition(abs(now.pill.height - last.pill.height) < 0.1 && abs(now.pill.width - last.pill.width) < 0.1 && abs(now.pillY - last.pillY) < 0.1 && abs(now.sink - last.sink) < 0.1, why)
                        precondition(now.pill.height >= last.pill.height && now.pill.width >= last.pill.width && abs(now.pillY) <= abs(last.pillY), "\(at), place \(slot) : la pastille s'écrase à \(i)")
                        precondition(abs(now.pillX) + now.pill.width / 2 <= now.bar.width / 2 + 0.001 && abs(now.pillY) + now.pill.height / 2 <= now.bar.height / 2 + 0.001, "\(at), place \(slot) : la pastille sort de la capsule à \(i)")
                        last = now
                    }
                }
            }
        }
        let m375 = DockMetrics(screen: 375, home: false)
        near(m.crest, 93, "le sommet du tampon, avec indicateur"); near(m375.crest, 83, "iPhone à bouton")
        precondition(m.rest == CGSize(width: 46, height: 30) && m375.rest == m.rest && DockMetrics(screen: 320, home: true).rest == m.rest, "la même pastille sur tous les écrans")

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
