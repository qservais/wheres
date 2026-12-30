import SwiftUI
import UIKit

/// Le plan illustré de Liège, cadré comme à l'écran Ville.
/// 14 Mo une fois décodé : préparé hors du fil principal, et rendu quand il est loin.
struct PlanSheet: View {
    @State private var plan: UIImage?
    @State private var near = false
    /// Déjà déplié une fois : il ne se redéploie pas en revenant.
    @State private var printed = false
    @Environment(\.accessibilityReduceMotion) private var still

    private static let sheet = CGSize(width: 690, height: 559)
    /// Ce qu'on en garde, en points du dessin : sans son cadre à l'ouest, sans la rose des vents à l'est, sans la légende du sud. Aucun nom de quartier
    /// ni repère n'est entamé, à aucune largeur (le même cadrage que l'écran Ville) ; « Guillemins », le plus au sud, garde 25 pt sous lui.
    private static let west: CGFloat = 4, east: CGFloat = 60, south: CGFloat = 512
    static let shown = CGSize(width: sheet.width - west - east, height: south)

    var body: some View {
        GeometryReader { g in
            let k = g.size.width / Self.shown.width // tout le plan dans la largeur : il rétrécit ou grandit avec l'écran, il ne se coupe plus
            ZStack(alignment: .topLeading) {
                T.paperLo
                if let plan {
                    Image(uiImage: plan).resizable().frame(width: Self.sheet.width * k, height: Self.sheet.height * k)
                        .offset(x: -Self.west * k).modifier(Unveil(p: printed || still ? 1 : 0, from: .bottom))
                }
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
        }
        .clipped().accessibilityHidden(true)
        .onSight(0) { near = $0 }
        .task(id: near) { await turn(near) }
    }
    private func turn(_ near: Bool) async {
        if near {
            guard plan == nil else { return }
            let ready = await AmeArt.liegeCarte.uiImage?.byPreparingForDisplay()
            guard !Task.isCancelled else { return }
            plan = ready
            guard !printed else { return }
            try? await Task.sleep(nanoseconds: 16_000_000) // une image : il a un départ d'où monter
            withAnimation(still ? nil : Motion.unveil) { printed = true }
        } else {
            do { try await Task.sleep(nanoseconds: 3_000_000_000) } catch { return }
            plan = nil
        }
    }
}
