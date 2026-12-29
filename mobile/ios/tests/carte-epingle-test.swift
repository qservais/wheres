// L'épingle du café choisi face au rond « Toi », sans simulateur. Depuis mobile/ :
// swiftc -parse-as-library ios/App/Shared/{Cafes,CafeGuide,Nav,MapContext}.swift ios/App/App/Map/PinLean.swift ios/tests/carte-epingle-test.swift -o /tmp/epingle && /tmp/epingle
import CoreGraphics
import Foundation

@main struct Check {
    typealias P = CGPoint
    static func main() {
        precondition(PinLean(tip: nil) == nil, "sans position ou sans café choisi : rien ne bouge")
        precondition(PinLean(tip: P(x: 60, y: 0)) == nil && PinLean(tip: P(x: 0, y: -PinLean.touch)) == nil, "de l'air entre les deux : l'épingle reste sur sa pointe")
        let sur = PinLean(tip: P(x: 2, y: 3))!
        precondition(sur.drawn == PinLean.rest && sur.shift == CGVector(dx: 10, dy: -33), "à 10 m : le dessin monte, du côté du café")
        precondition(PinLean(tip: P(x: -4, y: 0))!.drawn.x == -PinLean.rest.x, "café à gauche : l'épingle penche à gauche")
        for tip in [P(x: 0, y: 0), P(x: 19, y: 0), P(x: -10, y: 16), P(x: 0, y: -19)] {
            let lean = PinLean(tip: tip)!
            // La pointe dessinée quitte le rond (14 pt) : il reste entier, et le filet a une longueur qui se voit.
            precondition(hypot(lean.drawn.x, lean.drawn.y) >= 14 + 16 && hypot(lean.shift.dx, lean.shift.dy) >= 12, "le rond « Toi » reste dégagé")
            precondition(P(x: tip.x + lean.shift.dx, y: tip.y + lean.shift.dy) == lean.drawn, "le filet part de la vraie place")
            // L'étiquette ne passe pas sous l'épingle déplacée : elle se pose dessous.
            precondition(MeMark(groups: [], chosen: lean.drawn).name == P(x: 0, y: 32), "« Toi » se lit sous le rond")
        }
        print("épingle et « Toi » : ok")
    }
}
