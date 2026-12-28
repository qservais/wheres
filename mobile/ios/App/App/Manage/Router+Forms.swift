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
    func form(_ path: String, _ fields: FormFields, file: FormFile? = nil) async -> SiteAnswer? {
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
        writes += 1
        defer { writes -= 1 }
        var arguments: [String: Any] = ["path": path, "fields": fields.map { [$0.0, $0.1] }, "wait": file == nil ? 15000 : 60000]
        arguments["file"] = file.map { ["field": $0.field, "name": $0.name, "type": $0.type, "data": $0.data.base64EncodedString()] } ?? NSNull()
        guard let out = await call("""
        const b = new FormData(); for (const [k, v] of fields) b.append(k, v);
        if (file) b.append(file.field, new File([Uint8Array.from(atob(file.data), (c) => c.charCodeAt(0))], file.name, { type: file.type }));
        const r = await fetch(path, { method: 'POST', body: b, headers: { accept: 'application/json' }, signal: AbortSignal.timeout(wait) });
        let body = {}; try { body = await r.json(); } catch (e) {}
        return { status: r.status, body: body };
        """, arguments: arguments, within: file == nil ? 20 : 70), let status = out["status"] as? Int else { return nil }
        if 200..<300 ~= status { webStale = true }
        return SiteAnswer(status: status, body: out["body"] as? [String: Any] ?? [:])
    }
}
