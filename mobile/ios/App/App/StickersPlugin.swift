import Capacitor
import WidgetKit

// Reçoit la collection du site (src/scripts/native.ts, /api/stickers.json) pour le widget « Mes stickers » et iMessage.
@objc(StickersPlugin)
final class StickersPlugin: CAPPlugin, CAPBridgedPlugin {
    let identifier = "StickersPlugin"
    let jsName = "Stickers"
    let pluginMethods: [CAPPluginMethod] = [CAPPluginMethod(name: "save", returnType: CAPPluginReturnPromise)]

    /// { json }
    @objc func save(_ call: CAPPluginCall) {
        guard let json = call.getString("json"), StickerBook.save(Data(json.utf8)) else { return call.reject("Collection illisible") }
        WidgetCenter.shared.reloadTimelines(ofKind: "stickers")
        call.resolve()
    }
}
