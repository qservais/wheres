import Foundation

struct FormFile { let field, name, type: String; let data: Data }

extension AppRouter {
    /// La page du site d'où part tout envoi. Fausse : rien n'est parti, et on peut le dire.
    func siteThere() async -> Bool {
        #if DEBUG
        if Debug.stampBase != nil { return true }
        #endif
        return await siteBack(tries: 4)
    }
    /// Un formulaire du site : champs répétés et fichier compris, en même origine, avec sa session. Jamais rejoué. nil : pas de réponse, l'envoi a pu
    /// aboutir. Chemins de l'espace gérant, de la revendication et de la Gestion ; le site vérifie le droit à chaque fois.
    func form(_ path: String, by author: String?, _ fields: FormFields, file: FormFile? = nil) async -> SiteAnswer? {
        #if DEBUG
        if let base = Debug.stampBase { // faux site : rien ne part vers le vrai
            var request = URLRequest(url: URL(string: path, relativeTo: base)!, timeoutInterval: 8), body = URLComponents()
            body.queryItems = fields.map { URLQueryItem(name: $0.0, value: $0.1) } + (file.map { [URLQueryItem(name: $0.field, value: $0.name)] } ?? [])
            request.httpMethod = "POST"; request.httpBody = body.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
            request.setValue("application/json", forHTTPHeaderField: "accept"); request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "content-type")
            guard let (data, response) = try? await URLSession.shared.data(for: request), let http = response as? HTTPURLResponse else { return nil }
            return SiteAnswer(status: http.statusCode, body: (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:])
        }
        #endif
        return await posted(path, by: author, fields, file: file, stales: true, within: file == nil ? 15 : 60).map { SiteAnswer(status: $0.status, body: $0.body) }
    }
}
