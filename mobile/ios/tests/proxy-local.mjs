// Proxy HTTPS local devant le serveur de dev du dépôt, pour exercer le relais WebView de l'app contre le vrai code serveur.
//   node proxy.mjs <port https> <port du serveur de dev> <dossier des certificats> <fichier e2e.env> [NOM_DU_COOKIE]
// La session de test (scripts/e2e-prepare.ts) est ajoutée ICI aux requêtes : elle n'entre ni dans l'app ni dans un journal.
// WC_MAINTENANT=2026-12-22T10:00:00Z : l'instant commun de scripts/demo-accueil.ts, ajouté à chaque requête (l'app prend -WCNow).
// Le fichier `mode` à côté de ce script change le comportement en cours de route : membre (défaut), invite (aucune session),
// page (la page garde ses vrais cookies : déconnexion et changement de compte réels ; ouvrir /__session/NOM_DU_COOKIE pose cette session,
// puis rend Paramètres, où l'app relit tout), coupe (membre ; POST /api/visits/ ou /api/shop/… est transmis et traité, puis la connexion est coupée sans réponse : une réponse perdue).
import fs from 'node:fs'; import http from 'node:http'; import https from 'node:https'; import net from 'node:net'; import path from 'node:path';
const [port, up, certs, envFile, name = 'REVEAL_COOKIE'] = process.argv.slice(2);
const here = path.dirname(new URL(import.meta.url).pathname);
const mode = () => { try { return fs.readFileSync(path.join(here, 'mode'), 'utf8').trim(); } catch { return 'membre'; } };
const cookie = (name) => decodeURIComponent(fs.readFileSync(envFile, 'utf8').split('\n').find((l) => l.startsWith(name + '='))?.slice(name.length + 1) ?? '');
const session = cookie(name);
const mine = `https://localhost:${port}`, theirs = `http://localhost:${up}`;
const headers = (h) => {
  const out = { ...h, host: `localhost:${up}` };
  for (const k of ['origin', 'referer']) if (out[k]) out[k] = out[k].replace(mine, theirs);
  if (mode() === 'page') return out;
  const kept = (out.cookie ?? '').split(/;\s*/).filter((c) => c && !c.includes('better-auth.session_token'));
  if (mode() !== 'invite' && session) kept.push(`__Secure-better-auth.session_token=${session}`);
  if (process.env.WC_MAINTENANT) kept.push(`wc_maintenant=${process.env.WC_MAINTENANT}`);
  if (kept.length) out.cookie = kept.join('; '); else delete out.cookie;
  return out;
};
const server = https.createServer({ key: fs.readFileSync(path.join(certs, 'localhost.key')), cert: fs.readFileSync(path.join(certs, 'localhost.crt')) }, (req, res) => {
  const asked = mode() === 'page' && req.url.match(/^\/__session\/([A-Z_]+)\/?$/);
  if (asked) return res.writeHead(303, { location: '/fr/profil/parametres/', 'set-cookie': `__Secure-better-auth.session_token=${cookie(asked[1])}; Path=/; Secure; HttpOnly; SameSite=Lax` }).end();
  const cut = mode() === 'coupe' && req.method === 'POST' && /^\/api\/(visits|shop)\//.test(req.url);
  const out = http.request({ host: '::1', port: up, method: req.method, path: req.url, headers: headers(req.headers) }, (r) => {
    console.log(req.method, req.url.split('?')[0], r.statusCode, mode(), cut ? '(réponse coupée)' : '');
    if (cut) { r.resume(); return r.on('end', () => req.socket.destroy()); }
    const h = { ...r.headers };
    if (h.location) h.location = h.location.replace(theirs, mine);
    res.writeHead(r.statusCode, h); r.pipe(res);
  });
  out.on('error', () => { res.writeHead(502); res.end(); });
  req.pipe(out);
});
server.on('upgrade', (req, socket, head) => { // rechargement à chaud de Vite : relayé tel quel
  const to = net.connect(up, '::1', () => {
    to.write(`${req.method} ${req.url} HTTP/1.1\r\n` + Object.entries(headers(req.headers)).map(([k, v]) => `${k}: ${v}\r\n`).join('') + '\r\n'); to.write(head);
    socket.pipe(to); to.pipe(socket);
  });
  to.on('error', () => socket.destroy()); socket.on('error', () => to.destroy());
});
server.listen(port, '127.0.0.1', () => console.log('proxy prêt', mine, '→', theirs, session ? 'session de test chargée' : 'SANS session'));
