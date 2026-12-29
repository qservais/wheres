import UIKit
import UserNotifications

// À part de Reminders.swift, que le test en ligne de commande compile sans catalogue d'images (mobile/ios/tests/depart-test.swift).
extension Vignette {
    /// Le dessin, prêt à joindre. iOS prend le fichier pour lui : une copie par notification. Sans dessin, la notification part quand même.
    func piece() -> UNNotificationAttachment? {
        guard let png = NSDataAsset(name: "Avis-\(rawValue)")?.data else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("avis-\(UUID().uuidString).png")
        guard (try? png.write(to: file)) != nil else { return nil }
        guard let piece = try? UNNotificationAttachment(identifier: rawValue, url: file) else { try? FileManager.default.removeItem(at: file); return nil }
        return piece
    }
}
