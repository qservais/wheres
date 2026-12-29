import Foundation
import Security

/// Ma collection, écrite par l'app (StickersPlugin) et lue par le widget et iMessage. Le trousseau partagé sert de boîte commune
/// (droit keychain-access-groups) : rien à déclarer chez Apple, contrairement à un « App Group ».
struct StickerBook: Codable {
    struct Sticker: Codable, Equatable { let name: String; let art: String }
    struct Next: Codable, Equatable {
        let name: String
        let left: Int
        /// L'objectif se compte en cafés (pas en villes ni en avis). Absent d'une collection écrite avant cette version : on ne promet rien.
        var cafe: Bool?
        var oneCafeLeft: Bool { cafe == true && left == 1 }
        var line: String { oneCafeLeft ? "Plus qu’un café pour « \(name) »" : "Encore \(left)\(cafe == true ? " cafés" : "") pour « \(name) »" }
    }

    var total = 0
    var next: Next?
    /// Du plus récent au plus ancien.
    var stickers: [Sticker] = []

    private static let item: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "coffee.wheres.app.stickers", kSecAttrAccount: "collection"
    ]

    static func load() -> StickerBook? {
        var found: CFTypeRef?
        guard SecItemCopyMatching(item.merging([kSecReturnData: true]) { $1 } as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        let book = try? JSONDecoder().decode(StickerBook.self, from: data)
        if book?.total == 0 { try? FileManager.default.removeItem(at: Sticker.folder()) } // déconnecté : les dessins du compte partent aussi
        return book
    }

    /// Les `n` plus récents dont le dessin est là, chacun avec le sien : un nom ne s'affiche jamais à côté du dessin d'un autre.
    /// Un sticker que le site ne sert qu'au membre (secret obtenu) n'a pas d'adresse ici : il est passé, sans être nommé.
    /// Après deux échecs, on ne relit que les dessins gardés : hors ligne, le widget n'attend pas.
    func poses<Dessin>(_ n: Int, lire: (_ sticker: Sticker, _ rang: Int, _ reseau: Bool) async -> Dessin?) async -> [(sticker: Sticker, dessin: Dessin)] {
        var poses: [(sticker: Sticker, dessin: Dessin)] = [], echecs = 0
        for sticker in stickers where sticker.url != nil {
            guard poses.count < n else { break }
            if let dessin = await lire(sticker, poses.count, echecs < 2) { poses.append((sticker, dessin)) } else { echecs += 1 }
        }
        return poses
    }

    /// Faux si le contenu est illisible ou si le trousseau refuse.
    static func save(_ data: Data) -> Bool {
        guard (try? JSONDecoder().decode(StickerBook.self, from: data)) != nil else { return false }
        SecItemDelete(item as CFDictionary)
        // Lisible écran verrouillé : le widget se rafraîchit aussi à ce moment-là.
        return SecItemAdd(item.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]) { $1 } as CFDictionary, nil) == errSecSuccess
    }
}

extension StickerBook.Sticker {
    var url: URL? { art.hasPrefix("/brand/") ? URL(string: "https://wheres.coffee" + art) : nil }

    fileprivate static func folder() throws -> URL {
        try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("stickers")
    }

    /// Le dessin, téléchargé une fois puis gardé : un nouveau sticker du site n'exige pas de mise à jour de l'app.
    /// `reseau: false` : seulement s'il est déjà gardé.
    func file(reseau: Bool = true) async throws -> URL {
        guard let url else { throw URLError(.badURL) }
        let folder = try Self.folder()
        let file = folder.appendingPathComponent(art.replacingOccurrences(of: "/", with: "_"))
        if FileManager.default.fileExists(atPath: file.path) { return file }
        guard reseau else { throw URLError(.notConnectedToInternet) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 8))
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 500_000 else { throw URLError(.badServerResponse) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        return file
    }
}
