import CoreHaptics
import SwiftUI

// L'encre d'un cachet, et le choc du tampon.

/// Ce que l'encre a pris, en blanc : un appui plus lourd d'un côté, des plages usées, des points que le papier a gardés (Encre, Passport.swift).
/// Un dessin fixe par passage, posé en masque sur le cachet d'une visite notée : rien ne bouge au défilement. L'usure ordinaire est dans la matrice.
struct InkMask: View {
    let ink: Encre
    /// L'encre qui reste du côté le moins appuyé. Plus bas, le filet du cadre s'efface sur le papier : le cachet a l'air raté, pas à moitié sec.
    private static let least = 0.7
    var body: some View {
        Canvas { ctx, size in
            let side = min(size.width, size.height), whole = CGRect(origin: .zero, size: size)
            let at = { (x: Double, y: Double) in CGPoint(x: size.width * x, y: size.height * y) }
            let dx = cos(ink.lean) / 2, dy = sin(ink.lean) / 2
            ctx.fill(Path(whole), with: .linearGradient(Gradient(colors: [.white, .white.opacity(max(ink.light, Self.least))]), startPoint: at(0.5 - dx, 0.5 - dy), endPoint: at(0.5 + dx, 0.5 + dy)))
            ctx.blendMode = .destinationOut
            for w in ink.worn {
                let c = at(w.x, w.y), r = side * w.r
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .radialGradient(Gradient(colors: [.white.opacity(w.lost), .white.opacity(0)]), center: c, startRadius: 0, endRadius: r))
            }
            var dots = Path()
            for d in ink.dots { let c = at(d.x, d.y), r = side * d.r; dots.addEllipse(in: CGRect(x: c.x - r, y: c.y - r * 0.8, width: 2 * r, height: 1.6 * r)) }
            ctx.fill(dots, with: .color(.white))
        }
        .accessibilityHidden(true)
    }
}

/// Le choc du tampon : un coup net, puis une traîne très courte. À lui seul ; un téléphone sans moteur garde la vibration d'un gain confirmé.
@MainActor enum StampShock {
    private static var engine: CHHapticEngine?
    private static var player: CHHapticPatternPlayer?
    /// Le moteur démarre et le coup se prépare avant le choc : il tomberait en retard sur l'image.
    static func ready() {
        engine = nil; player = nil
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics, let new = try? CHHapticEngine() else { return }
        new.playsHapticsOnly = true // ni session audio, ni musique coupée
        new.isAutoShutdownEnabled = true
        new.start { failed in
            guard failed == nil else { return }
            Task { @MainActor in engine = new; player = try? new.makePlayer(with: blow()) }
        }
    }
    static func hit() {
        do { guard let player else { return Haptic.success() }; try player.start(atTime: CHHapticTimeImmediate) } catch { Haptic.success() }
    }
    private static func blow() throws -> CHHapticPattern {
        let set = { (strong: Float, sharp: Float) in [CHHapticEventParameter(parameterID: .hapticIntensity, value: strong), CHHapticEventParameter(parameterID: .hapticSharpness, value: sharp)] }
        let events = [CHHapticEvent(eventType: .hapticTransient, parameters: set(1, 0.85), relativeTime: 0),
                      CHHapticEvent(eventType: .hapticContinuous, parameters: set(0.38, 0.15) + [CHHapticEventParameter(parameterID: .decayTime, value: 0.09), CHHapticEventParameter(parameterID: .sustained, value: 0)], relativeTime: 0.02, duration: 0.1)]
        return try CHHapticPattern(events: events, parameters: [])
    }
}

/// Le tampon de la barre, en volume : la même silhouette que son pictogramme, le même Miel. Il n'existe que le temps de frapper.
struct StampTool: View {
    let side: CGFloat
    var body: some View {
        VStack(spacing: -side * 0.02) {
            Circle().fill(T.miel).overlay(Circle().strokeBorder(T.cobalt, lineWidth: line)).frame(width: side * 0.4, height: side * 0.4).zIndex(1)
            Neck().fill(T.miel).overlay(Neck().stroke(T.cobalt, lineWidth: line)).frame(width: side * 0.34, height: side * 0.26)
            UnevenBase().fill(T.miel).overlay(UnevenBase().stroke(T.cobalt, lineWidth: line)).frame(width: side, height: side * 0.24)
            Rectangle().fill(T.cobalt).frame(width: side * 0.94, height: side * 0.05)
        }
        .accessibilityHidden(true)
    }
    private var line: CGFloat { max(2, side * 0.022) }
    private struct Neck: Shape { func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.minX + r.width * 0.26, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX - r.width * 0.26, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath() } } }
    private struct UnevenBase: Shape {
        func path(in r: CGRect) -> Path {
            let c = r.height * 0.55
            return Path { p in
                p.move(to: CGPoint(x: r.minX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.minY + c)); p.addQuadCurve(to: CGPoint(x: r.minX + c, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
                p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY)); p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + c), control: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.closeSubpath()
            }
        }
    }
}
