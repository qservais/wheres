import SwiftUI
import WebKit

/// Écrire au site : l'envoi, son avancée, son annulation. Tout part de la webview, en même origine, avec la session du site.
extension AppRouter {
    /// Ouvrir une feuille d'écriture. Son brouillon l'attend s'il y en a un.
    /// `again` : au retour de la connexion, tel qu'on l'avait laissé.
    func write(_ what: Writing, again: Bool = false) {
        Haptic.action()
        write.open()
        if !again { write.asked(what) }
        guard sheet != nil else { sheet = .write(what); return }
        sheet = nil // une feuille à la fois : celle-ci attend que l'autre soit partie
        Task { try? await Task.sleep(nanoseconds: 500_000_000); if sheet == nil { sheet = .write(what) } }
    }
    /// Corriger un passage qu'on a sous les yeux : la feuille n'a rien à relire.
    func correct(_ visit: Passport.Visit) { write.know(VisitFacts(visit)); write(.visit(visit.id)) }

    /// La connexion, puis retour à cette feuille et à son brouillon (signedInAgain).
    func signIn(toWrite what: Writing) {
        write.lapse()
        learned(signedIn: false)
        openLogin(.sheet(next: nil), follow: false)
        wish = .write(what)
    }

    /// Un formulaire du site, avec sa photo, ou un corps JSON. Statuts à part : `Verdict.notSent`, rien n'est parti ; `Verdict.cut`, coupé avant la fin,
    /// donc jamais lu par le site. nil : pas de réponse, l'écriture a pu avoir lieu.
    func submit(_ path: String, _ fields: [(String, String)], json: String = "", photo: Data? = nil, progress: @escaping (Double) -> Void = { _ in }) async -> SiteAnswer? {
        #if DEBUG
        if let base = Debug.stampBase { return await Self.submitTest(path, fields, json: json, photo: photo, base: base) }
        #endif
        guard await siteBack(tries: 10) else { return SiteAnswer(status: Verdict.notSent) }
        writes += 1
        defer { writes -= 1 }
        let watch = photo == nil ? nil : Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                if let n = await call("return { n: globalThis.__wcUp ? globalThis.__wcUp.done : 0 };", arguments: [:], within: 2)?["n"] as? Double, !Task.isCancelled { progress(n) }
            }
        }
        defer { watch?.cancel() }
        let wait = photo == nil ? 15.0 : 60
        guard let out = await call("""
        if (!navigator.onLine) return { status: 0 };
        const b = new FormData(); for (const [k, v] of fields) b.append(k, v);
        if (photo) { const s = atob(photo), u = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) u[i] = s.charCodeAt(i); b.append('photo', new Blob([u], { type: 'image/jpeg' }), 'photo.jpg'); }
        const x = new XMLHttpRequest(), up = globalThis.__wcUp = { x: x, done: 0, sent: false };
        return await new Promise((ok) => {
          x.open('POST', path); x.timeout = ms; x.setRequestHeader('accept', 'application/json');
          if (json) x.setRequestHeader('content-type', 'application/json');
          x.upload.onprogress = (e) => { if (e.lengthComputable) up.done = e.loaded / e.total; };
          x.upload.onload = () => { up.sent = true; up.done = 1; };
          x.onload = () => {
            let j = null; try { j = JSON.parse(x.responseText); } catch (e) {}
            ok({ status: x.status, body: j && typeof j === 'object' && !Array.isArray(j) ? j : { text: x.responseText.slice(0, 200) }, retry: Number(x.getResponseHeader('retry-after')) || 0 });
          };
          x.onerror = x.ontimeout = () => ok({ lost: true });
          x.onabort = () => ok(up.sent ? { lost: true } : { status: -1 });
          x.send(json || b);
        });
        """, arguments: ["path": path, "fields": fields.map { [$0.0, $0.1] }, "json": json, "photo": photo?.base64EncodedString() ?? "", "ms": wait * 1000], within: wait + 5), let status = out["status"] as? Int else { return nil }
        if 200..<300 ~= status { webStale = true }
        return SiteAnswer(status: status, body: out["body"] as? [String: Any] ?? [:], retryAfter: (out["retry"] as? Double).flatMap { $0 > 0 ? $0 : nil })
    }
    /// Couper un envoi, tant que la photo n'est pas partie en entier. Après, le site l'a : on attend sa réponse.
    func cutUpload() async { _ = await call("const u = globalThis.__wcUp; if (u && !u.sent) u.x.abort(); return {};", arguments: [:], within: 2) }

    /// Le site a changé : Passeport, journal, fiche et solde se relisent.
    func wrote() { passport.outdated(); reread(); Task { await readMe() } }

    #if DEBUG
    /// Le faux site : le même formulaire, sans webview.
    private static func submitTest(_ path: String, _ fields: [(String, String)], json: String, photo: Data?, base: URL) async -> SiteAnswer? {
        guard let url = URL(string: path, relativeTo: base) else { return nil }
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8), b = Data(), mark = "essai-\(UUID().uuidString)"
        r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "accept")
        if json.isEmpty {
            for (k, v) in fields { b.append(Data("--\(mark)\r\nContent-Disposition: form-data; name=\"\(k)\"\r\n\r\n\(v)\r\n".utf8)) }
            if let photo { b.append(Data("--\(mark)\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"photo.jpg\"\r\nContent-Type: image/jpeg\r\n\r\n".utf8)); b.append(photo); b.append(Data("\r\n".utf8)) }
            b.append(Data("--\(mark)--\r\n".utf8))
        } else { b = Data(json.utf8) }
        r.setValue(json.isEmpty ? "multipart/form-data; boundary=\(mark)" : "application/json", forHTTPHeaderField: "content-type")
        r.httpBody = b
        guard let (data, response) = try? await URLSession.shared.data(for: r), let http = response as? HTTPURLResponse else { return nil }
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? ["text": String(String(decoding: data, as: UTF8.self).prefix(200))]
        return SiteAnswer(status: http.statusCode, body: body, retryAfter: http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init))
    }
    #endif
}
