import Foundation

extension AppRouter {
    /// Ce que le site a répondu. `status` 0 (`Verdict.notSent`) : rien n'est parti ; -1 (`Verdict.cut`) : coupé avant la fin, jamais lu par le site.
    struct Posted { let status: Int; let body: [String: Any]; let at: String; let retryAfter: Double? }

    /// Le seul endroit d'où l'app écrit sur le site : tampon, cœur, signet, Boutique, réglages, compte, gérant, Gestion, avis et propositions. Un POST
    /// depuis la webview, en même origine, avec sa session, jamais rejoué. nil : pas de réponse, l'écriture a pu avoir lieu.
    /// Toute garde sur les écritures (en-tête, compte attendu) se pose ici, une fois. Seul le lien de connexion part ailleurs : c'est un GET (`send(follow:)`).
    /// `by` : le membre que l'écran croyait connecté au moment du geste (`who`), pas au départ : « » pour un invité, nil si l'app ne le savait pas. Le site
    /// refuse d'écrire pour un autre (`x-wc-who`, 409) ; l'app relit alors le compte (`disowned`). Rien n'est renvoyé tout seul.
    /// `quiet` : un envoi que personne n'a demandé ; refusé, il ne se dit pas.
    /// `only` : ne part que si le site reconnaît encore ce compte (409 sinon). `bare` : la réponse porte un jeton de session, seuls un code, une erreur
    /// et « supprimé » passent le pont. `tracked` : l'envoi se suit et se coupe (`uploaded`, `cutUpload`). `stales` : réussi, ce que l'app montre est à relire (`webStale`).
    func post(_ path: String, by author: String?, _ fields: [(String, String)] = [], json: String? = nil, file: FormFile? = nil, only: String = "", bare: Bool = false, tracked: Bool = false, stales: Bool = false, quiet: Bool = false, within: Double = 15) async -> Posted? {
        let auth = path.hasPrefix("/api/auth/") // se connecter ou partir : ces routes n'écrivent pour personne
        guard let who = auth ? "" : await writer(author) else {
            if !quiet { login.refused() }
            return Posted(status: Verdict.notSent, body: [:], at: "", retryAfter: nil)
        }
        guard siteReady != nil else { return Posted(status: Verdict.notSent, body: [:], at: "", retryAfter: nil) }
        writes += 1
        defer { writes -= 1 }
        var arguments: [String: Any] = ["path": path, "fields": fields.map { [$0.0, $0.1] }, "json": json ?? "", "who": auth ? NSNull() : who as Any, "only": only, "bare": bare, "tracked": tracked, "ms": within * 1000]
        arguments["file"] = file.map { ["field": $0.field, "name": $0.name, "type": $0.type, "data": $0.data.base64EncodedString()] } ?? NSNull()
        guard let out = await call("""
        if (navigator.onLine === false) return { status: 0 };
        if (only) {
          const s = await fetch('/api/auth/get-session', { cache: 'no-store', headers: { accept: 'application/json' }, signal: AbortSignal.timeout(8000) });
          const u = s.ok ? await s.json() : null;
          if (!s.ok || !u || !u.user) return { status: s.ok ? 401 : 503 };
          if (u.user.id.slice(0, 8) !== only) return { status: 409, body: { error: 'autre_compte' } };
        }
        const b = new FormData(); for (const [k, v] of fields) b.append(k, v);
        if (file) b.append(file.field, new File([Uint8Array.from(atob(file.data), (c) => c.charCodeAt(0))], file.name, { type: file.type }));
        const x = new XMLHttpRequest(), up = { x: x, done: 0, sent: false }, text = (v) => typeof v === 'string' ? v : '';
        if (tracked) globalThis.__wcUp = up;
        return await new Promise((ok) => {
          x.open('POST', path); x.timeout = ms; x.setRequestHeader('accept', 'application/json');
          if (who !== null) x.setRequestHeader('x-wc-who', who);
          if (json) x.setRequestHeader('content-type', 'application/json');
          x.upload.onprogress = (e) => { if (e.lengthComputable) up.done = e.loaded / e.total; };
          x.upload.onload = () => { up.sent = true; up.done = 1; };
          x.onload = () => {
            let j = null; try { j = JSON.parse(x.responseText); } catch (e) {}
            const o = j && typeof j === 'object' && !Array.isArray(j) ? j : null;
            ok({ status: x.status, body: bare ? { code: text(o?.code), error: text(o?.error), deleted: o?.deleted === true } : o ?? { text: x.responseText.slice(0, 200) },
              at: x.responseURL, retry: Number(x.getResponseHeader('x-retry-after') || x.getResponseHeader('retry-after')) || 0 });
          };
          x.onerror = x.ontimeout = () => ok({ lost: true });
          x.onabort = () => ok(up.sent ? { lost: true } : { status: -1 });
          x.send(json || (fields.length || file ? b : null));
        });
        """, arguments: arguments, within: within + (only.isEmpty ? 5 : 13)), let status = out["status"] as? Int else { return nil }
        if status == 409, (out["body"] as? [String: Any])?["error"] as? String == "autre_compte" {
            let status = await disowned(who)
            if status == 409, !quiet, only.isEmpty { login.refused() } // la suppression a sa phrase
            return Posted(status: status, body: only.isEmpty ? [:] : ["error": "autre_compte"], at: "", retryAfter: nil)
        }
        if stales, 200..<300 ~= status { webStale = true }
        return Posted(status: status, body: out["body"] as? [String: Any] ?? [:], at: out["at"] as? String ?? "", retryAfter: (out["retry"] as? Double).flatMap { $0 > 0 ? $0 : nil })
    }
    /// La même, pour qui ne distingue pas « rien n'est parti » d'un silence.
    func posted(_ path: String, by author: String?, _ fields: [(String, String)] = [], json: String? = nil, file: FormFile? = nil, only: String = "", bare: Bool = false, stales: Bool = false, quiet: Bool = false, within: Double = 15) async -> Posted? {
        await post(path, by: author, fields, json: json, file: file, only: only, bare: bare, stales: stales, quiet: quiet, within: within).flatMap { $0.status > 0 ? $0 : nil }
    }

    /// La part partie de l'envoi suivi, de 0 à 1.
    func uploaded() async -> Double? { await call("return { n: globalThis.__wcUp ? globalThis.__wcUp.done : 0 };", arguments: [:], within: 2)?["n"] as? Double }
    /// Couper un envoi, tant que la photo n'est pas partie en entier. Après, le site l'a : on attend sa réponse.
    func cutUpload() async { _ = await call("const u = globalThis.__wcUp; if (u && !u.sent) u.x.abort(); return {};", arguments: [:], within: 2) }
}
