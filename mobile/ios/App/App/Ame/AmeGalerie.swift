#if DEBUG
import SwiftUI

/// Une pièce du socle sur tout l'écran, en debug seulement : `-WCAme Papier` au lancement.
struct AmeGalerie: View {
    let piece: String

    var body: some View {
        Group {
            switch piece {
            case "Mouvement": AmeMouvementDemo()
            case "Papier": AmePapierDemo()
            case "Mascotte": AmeMascotteDemo()
            case "Photo": AmePhotoDemo()
            case "Pictos": AmePictosDemo()
            case "Livret": AmeLivretDemo()
            case "Autocollant": AmeAutocollantDemo()
            case "Encre": AmeEncreDemo()
            default: Text(verbatim: "Pièce inconnue : \(piece)")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(T.crema.ignoresSafeArea())
    }
}
#endif
