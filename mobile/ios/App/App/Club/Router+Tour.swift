import Foundation

enum TourAct: String { case state, start, stop }
enum TourAnswer: Equatable {
    case on, off
    /// Un autre tour est en cours, et on n'a pas demandé à le remplacer.
    case other
    /// Les activités en direct sont coupées dans Réglages.
    case denied
    case failed
    /// Parti, sans réponse : le tour a pu commencer, ou s'arrêter.
    case unsure
}

extension AppRouter {
    /// Le Coffee Tour appartient au script du site (coffee-tour.ts) : il l'avance après chaque visite, et arrête une activité dont il ne trouve pas la
    /// session. L'app écrit donc la même session, au même endroit, et passe par le même plugin (TourPlugin). Il faut le monde de la page : le pont y vit.
    func tour(_ act: TourAct, path: String, label: String = "", ids: [String] = [], replace: Bool = false) async -> TourAnswer {
        guard await siteBack(), let page = siteReady else { return .failed }
        let js = """
        const KEY = 'wc:app:tour', LIFE = 8 * 36e5, run = (m, o) => window.Capacitor.nativePromise('Tour', m, o), told = () => document.dispatchEvent(new Event('wc:tour'));
        const me = document.querySelector('meta[name="wc-me"]')?.content ?? '';
        const t = JSON.parse(localStorage.getItem(KEY) ?? 'null'), live = !!t && t.me === me && Date.now() - t.at < LIFE;
        if (act === 'state') return live && t.path === path ? 'on' : 'off';
        if (act === 'stop') { localStorage.removeItem(KEY); told(); try { await run('end', {}); } catch (e) {} return 'off'; }
        if (live && t.path !== path && !replace) return 'other';
        try {
        const r = await fetch('/api/proximite.json', { signal: AbortSignal.timeout(8000) }), { cafes } = await r.json();
        if (!me || !ids.some((id) => id in cafes)) return 'failed';
        const seen = ids.filter((id) => cafes[id]?.seen), at = Date.now(), { on } = await run('start', { label, path, ids, seen, until: at + LIFE });
        if (!on) return 'denied';
        localStorage.setItem(KEY, JSON.stringify({ me, path, ids, at, done: seen.length })); told();
        return 'on';
        } catch (e) { return 'failed'; }
        """
        let out = await firstAnswer(within: 25) { try? await page.callAsyncJavaScript(js, arguments: ["act": act.rawValue, "path": path, "label": label, "ids": ids, "replace": replace], in: nil, contentWorld: .page) as? String }
        switch out { case "on": return .on; case "off": return .off; case "denied": return .denied; case "other": return .other; case "failed": return .failed; default: return act == .state ? .failed : .unsure }
    }
}
