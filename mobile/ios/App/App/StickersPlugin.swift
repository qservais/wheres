import Capacitor
import WidgetKit

// Reçoit la collection du site (src/scripts/native.ts, /api/stickers.json) pour les widgets et iMessage.
@objc(StickersPlugin)
final class StickersPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "StickersPlugin"
    let jsName = "Stickers"
    let pluginMethods: [CAPPluginMethod] = [CAPPluginMethod(name: "save", returnType: CAPPluginReturnPromise)]

    /// { json }
    @objc func save(_ call: CAPPluginCall) {
        if AppRouter.plancheInventee { return call.resolve() } // recette seulement : la page du site n'écrit pas par-dessus
        guard let json = call.getString("json"), StickerBook.save(Data(json.utf8)) else { return call.reject("Collection illisible") }
        WidgetCenter.shared.reloadAllTimelines() // « Plus qu'un café ! » du café proche en dépend aussi
        call.resolve()
    }
}
