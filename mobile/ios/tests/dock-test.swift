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
        // Replié, le grain ne reste sur aucune commande : il monte juste au-dessus, ou dans l'intervalle entre deux.
        for (w, h, home) in [(375.0, 667.0, false), (390, 844, true), (440, 956, true)] {
            let d = DockMetrics(screen: w, home: home), page = CGRect(x: 0, y: 0, width: w, height: h), bottom = h - Double(d.foot)
            let line = { (top: Double, tall: Double) in CGRect(x: 16, y: top, width: w - 32, height: tall) }
            precondition(d.aside(in: page, commands: []) == 0 && d.aside(in: page, commands: [line(bottom - 48 - 60, 44)]) == 0, "rien dessous : il reste")
            for top in stride(from: bottom - 100, through: bottom, by: 3) {
                let lines = [line(top, 50), line(top - 120, 44)], up = Double(d.aside(in: page, commands: lines))
                let grain = CGRect(x: w / 2 + Double(d.shut) - 24, y: bottom - 48 - up, width: 48, height: 48)
                precondition(up <= 140 && !lines.contains { $0.intersects(grain) }, "\(w) : à \(top), le grain couvre une commande")
            }
            precondition(d.aside(in: page, commands: [], now: 60) == 60 && d.aside(in: page, commands: [line(bottom - 48 - 60, 44)], now: 60) != 60, "écarté, il y reste tant que rien ne l'y gêne")
            // Film 10 de la revue : la ligne « Cafés Ubuntu ↗ » (deux lignes de texte), puis « Explorer les quartiers → », flèche au bord droit. Là où il arrive, il ne couvre rien.
            for rows in [[CGRect(x: w * 0.55, y: h - 67, width: w * 0.45 - 16, height: 52)], [line(h - 74, 44)], [line(h - 74, 44), line(h - 135, 44)]] {
                let up = Double(d.aside(in: page, commands: rows)), grain = CGRect(x: w / 2 + Double(d.shut) - 24, y: bottom - 48 - up, width: 48, height: 48)
                precondition(up > 0 && !rows.contains { $0.intersects(grain) } && d.aside(in: page, commands: rows, now: CGFloat(up)) == CGFloat(up), "\(w) : la flèche reste sous le grain, ou il n'y tient pas")
            }
            precondition(d.aside(in: page, commands: [CGRect(x: 16, y: bottom - 40, width: 180, height: 44)]) == 0, "une commande à gauche ne le dérange pas")
            precondition(d.aside(in: page, commands: [line(bottom - 400, 500)]) == 0, "nulle part de libre : il ne s'en va pas")
        }
        precondition(m.nearest(to: 5) == 2, "lâché sur le tampon : aucun onglet")
        precondition(abs(m.under(m.x(slot: 0.4)) - 0.08) < 1e-9 && abs(m.under(m.x(slot: 0.6)) - 0.92) < 1e-9, "aimantée : un cinquième vers le doigt")
        // Le grain se range au bout droit : il roule vers la droite, sans glisser, du chemin qu'il fait, et arrive debout.
        for (screen, long, short) in [(375, -685.5, -37.9), (393, -723.0, -43.3), (402, -741.8, -45.9), (440, -821.2, -57.3)] { // depuis l'Accueil, depuis la Boutique
            let o = DockMetrics(screen: CGFloat(screen), home: true)
            let a = o.pose(Fold(p: 0), slot: 0).roll * 180 / .pi, b = o.pose(Fold(p: 0), slot: 4).roll * 180 / .pi
            precondition(abs(a - long) < 1 && abs(b - short) < 1, "\(screen) : le grain roule de \(a)° et de \(b)°")
            for slot in [0.0, 1, 3, 4] {
                let from = o.pose(Fold(p: 0), slot: slot), to = o.pose(Fold(p: 1), slot: slot)
                near(CGFloat(from.roll) * DockMetrics.grain / 2, Double(from.pillX - to.pillX), "\(screen), place \(slot) : il glisse"); precondition(to.roll == 0, "il arrive penché")
            }
        }

        // Image par image : écran, p, place, appui ; puis capsule (l, h), descente, pastille (x, y, l, h), tampon (échelle, y), semelle, milieu de la capsule.
        let frames: [(CGFloat, Double, Double, Double, [Double])] = [
            (393, 0, 0, 0, [369, 60, 0, -142.375, -9, 46, 30, 1, -10, 3, 0]),
            (393, 0.1, 0.5, 0, [362.022, 59.739, 0.13, -100.451, -5.4, 56.843, 27.96, 0.964, -8.203, 2.5, 3.489]),
            (393, 0.25, 0, 0, [309.685, 57.783, 1.109, -86.409, 0, 46.37, 33.326, 0.911, -4.725, 1.75, 29.658]),
            (393, 0.5, 0, 0, [222.457, 54.522, 2.739, -4.106, 0, 46.913, 38.217, 0.821, 1.072, 0.5, 73.272]),
            (393, 0.75, 0, 1, [135.228, 51.261, 4.37, 78.197, 0, 47.457, 43.109, 0.786, 6.37, 0, 116.886]),
            (375, 0.4, 3.3, 0.5, [245.609, 55.826, 2.087, 110.217, 0, 51.408, 34.362, 0.857, -0.246, 0.665, 52.696]),
            (440, 0.6, 4, 0, [208, 53.217, 3.391, 173.565, 0, 47.13, 40.174, 0.786, 3.391, 0, 104]),
            (320, 0.15, 1, 1, [277.13, 59.087, 0.457, -44.152, -3.15, 46.152, 31.37, 0.979, -5.043, 0.742, 9.435]),
            (402, 0.12, 3, 0, [363.652, 59.478, 0.261, 75.326, -4.5, 46.087, 30.783, 0.957, -7.739, 2.4, 7.174]),
            (393, 1, 4, 0, [48, 48, 6, 160.5, 0, 48, 48, 0.786, 6, 0, 160.5]),
        ]
        for (screen, p, slot, press, want) in frames {
            let o = DockMetrics(screen: screen, home: true).pose(Fold(p: p), slot: slot, press: press)
            for (a, b) in zip([o.bar.width, o.bar.height, o.sink, o.pillX, o.pillY, o.pill.width, o.pill.height, o.stamp, o.stampY, o.sole, o.shift], want) { near(a, b, "écran \(screen), p \(p), place \(slot)") }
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
                precondition(open.bar == CGSize(width: o.width, height: 60) && shut.bar == CGSize(width: 48, height: 48) && shut.pill == shut.bar && shut.pillX == shut.shift && shut.pillY == 0, "\(at) : replié, c'est le grain")
                // Le grain est au bout droit de la capsule, hors du milieu de la colonne : son bord droit est le sien, à 12 du bord de l'écran, et
                // tout le grain, marge de vinyle comprise, est à droite du milieu de l'écran d'au moins sa largeur.
                precondition(open.shift == 0 && shut.shift == o.shut, "\(at) : où se range le grain"); near(shut.shift + 24, Double(o.width / 2), "\(at) : le bout droit")
                precondition(shut.shift - 24 - DockMetrics.cut >= DockMetrics.grain, "\(at) : le grain mord sur le milieu de la colonne")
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
                    precondition(abs(swap.pillX - swap.shift) - swap.pill.width / 2 > o.stamp * swap.stamp / 2, "\(at), place \(slot) : l'échange des calques se verrait")
                    var last = o.pose(Fold(p: 0), slot: slot)
                    for i in 1...1000 {
                        let now = o.pose(Fold(p: Double(i) / 1000), slot: slot), why = "\(at), place \(slot) : saut à \(i)"
                        precondition(abs(now.bar.width - last.bar.width) < 0.5 && abs(now.pillX - last.pillX) < 0.5 && abs(now.stampY - last.stampY) < 0.1 && now.bar.width <= last.bar.width, why)
                        precondition(abs(now.pill.height - last.pill.height) < 0.1 && abs(now.pill.width - last.pill.width) < 0.1 && abs(now.pillY - last.pillY) < 0.1 && abs(now.sink - last.sink) < 0.1, why)
                        precondition(now.pill.height >= last.pill.height && now.pill.width >= last.pill.width && abs(now.pillY) <= abs(last.pillY), "\(at), place \(slot) : la pastille s'écrase à \(i)")
                        precondition(abs(now.pillX - now.shift) + now.pill.width / 2 <= now.bar.width / 2 + 0.001 && abs(now.pillY) + now.pill.height / 2 <= now.bar.height / 2 + 0.001, "\(at), place \(slot) : la pastille sort de la capsule à \(i)")
                        // Le bout droit de la capsule ne bouge pas, son milieu ne fait qu'aller à droite : rien ne repasse par le milieu de l'écran.
                        precondition(abs(now.shift + now.bar.width / 2 - o.width / 2) < 0.001 && now.shift >= last.shift && abs(now.shift - last.shift) < 0.25, why)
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
