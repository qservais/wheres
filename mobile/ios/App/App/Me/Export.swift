import UIKit

/// « Exporter mes données ». Une webview ne sait pas quoi faire d'un téléchargement : l'app demande le fichier au site et ouvre la feuille d'iOS
/// (Enregistrer dans Fichiers, Mail, AirDrop). La copie qu'elle lui prête disparaît quand la feuille se ferme.
extension AppRouter {
    private static let exported = FileManager.default.temporaryDirectory.appendingPathComponent("wheres-coffee-export.json")
    /// Au lancement aussi : l'app a pu s'arrêter feuille ouverte.
    static func dropExport() { try? FileManager.default.removeItem(at: exported) }

    /// Retour au premier plan : sans feuille ouverte, plus rien ne se sert de la copie.
    func tidyExport() { if exportSheet == nil, !exporting { Self.dropExport() } }
    /// Le membre part : sa feuille et sa copie aussi.
    func closeExport() { exportSheet?.presentingViewController?.dismiss(animated: true); Self.dropExport() }

    func exportData() {
        guard !exporting else { return }
        exporting = true
        Haptic.action()
        Task {
            defer { exporting = false }
            let life = passport.life
            guard await siteBack(), let out = await call("""
            const r = await fetch('/api/account/export/', { cache: 'no-store', signal: AbortSignal.timeout(20000) });
            return { status: r.status, text: r.ok ? await r.text() : '' };
            """, arguments: [:], within: 25), life == passport.life else { return say("Le service ne répond pas. Réessaie.") }
            if out["status"] as? Int == 401 { learned(signedIn: false); return say("Reconnecte-toi pour exporter tes données.") }
            guard out["status"] as? Int == 200, let text = out["text"] as? String,
                  (try? Data(text.utf8).write(to: Self.exported, options: [.atomic, .completeFileProtection])) != nil,
                  var top = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow?.rootViewController }).first else { Self.dropExport(); return say("Impossible pour le moment. Réessaie.") }
            while let next = top.presentedViewController { top = next }
            let sheet = UIActivityViewController(activityItems: [Self.exported], applicationActivities: nil)
            sheet.completionWithItemsHandler = { action, done, _, _ in if done || action == nil { Self.dropExport() } } // une action annulée laisse la feuille ouverte : la copie sert encore
            top.present(sheet, animated: true)
            exportSheet = sheet.presentingViewController == nil ? nil : sheet
            if exportSheet == nil { Self.dropExport(); say("Impossible pour le moment. Réessaie.") }
        }
    }
}
