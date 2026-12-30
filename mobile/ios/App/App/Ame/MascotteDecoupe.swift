import SwiftUI
import UIKit

/// Une pose du grain découpée aux ciseaux : le même dessin, posé sur son papier Crema, avec sa marge. Sur une photo, un plan ou du Cobalt, le trait seul se
/// perdrait. Rien n'est redessiné : la silhouette se tire de la pose elle-même (ce qui n'est pas dehors est dedans).
struct GrainCut: View {
    let pose: GrainPose
    let side: CGFloat
    @State private var cut: UIImage?

    init(_ pose: GrainPose, side: CGFloat) { self.pose = pose; self.side = side; _cut = State(initialValue: Self.kept.object(forKey: Self.key(pose, side))) }

    var body: some View {
        ZStack { if let cut { Image(uiImage: cut).resizable() } }
            .frame(width: side, height: side).allowsHitTesting(false).accessibilityHidden(true)
            .task(id: pose) {
                let pose = pose, side = side
                if let ready = Self.kept.object(forKey: Self.key(pose, side)) { cut = ready; return }
                guard let art = UIImage(named: pose.asset), let ready = await art.byPreparingForDisplay() else { return } // lu du catalogue hors du fil principal, un dessin pouvait faire tomber l'app
                guard let made = await Task.detached(priority: .userInitiated, operation: { Self.make(ready, side: side) }).value else { return }
                Self.kept.setObject(made, forKey: Self.key(pose, side))
                if !Task.isCancelled { cut = made }
            }
    }

    private static let kept: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 12; return c }()
    private static func key(_ pose: GrainPose, _ side: CGFloat) -> NSString { "\(pose.rawValue)-\(Int(side))" as NSString }

    private nonisolated static func make(_ art: UIImage, side: CGFloat) -> UIImage? {
        let n = Int(side * 3), margin: CGFloat = 3.2, box = CGRect(x: margin, y: margin, width: side - 2 * margin, height: side - 2 * margin)
        let format = UIGraphicsImageRendererFormat(); format.scale = 3; format.opaque = false
        // Le trait épaissi de sa marge : il ferme la silhouette, et donne le bord du papier.
        let thick = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            for k in 0..<20 { let a = Double(k) / 20 * 2 * .pi; art.draw(in: box.offsetBy(dx: margin * cos(a), dy: margin * sin(a))) }
        }
        var ink = [UInt8](repeating: 0, count: n * n)
        guard let drawn = thick.cgImage, let read = CGContext(data: &ink, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return nil }
        read.draw(drawn, in: CGRect(x: 0, y: 0, width: n, height: n))
        // Dehors : tout ce qu'on atteint depuis le bord sans croiser le trait.
        var paper = [UInt8](repeating: 255, count: n * n), line: [Int] = []
        func out(_ i: Int) { if paper[i] == 255, ink[i] < 128 { paper[i] = ink[i] * 2; line.append(i) } }
        for k in 0..<n { out(k); out((n - 1) * n + k); out(k * n); out(k * n + n - 1) }
        while let i = line.popLast() {
            let x = i % n
            if x > 0 { out(i - 1) }; if x < n - 1 { out(i + 1) }; if i >= n { out(i - n) }; if i < n * (n - 1) { out(i + n) }
        }
        guard let data = CGDataProvider(data: Data(paper) as CFData),
              let mask = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { c in
            let whole = CGRect(x: 0, y: 0, width: side, height: side)
            c.cgContext.saveGState()
            c.cgContext.translateBy(x: 0, y: side); c.cgContext.scaleBy(x: 1, y: -1) // un masque se lit de bas en haut
            c.cgContext.clip(to: whole, mask: mask)
            c.cgContext.setFillColor(UIColor(hex: DesignTokens.crema).cgColor); c.cgContext.fill(whole)
            c.cgContext.restoreGState()
            art.draw(in: box)
        }
    }
}
