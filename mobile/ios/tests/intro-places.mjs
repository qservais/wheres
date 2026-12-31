// Fabrique fixtures/intro-places.json : ce que scene.js, le moteur de référence, pose à chaque instant.
//   node mobile/ios/tests/intro-places.mjs <scene.js>   (depuis la racine du dépôt ; à refaire si poses.json change)
import { readFileSync, writeFileSync } from 'node:fs';
const source = readFileSync(process.argv[2], 'utf8'), poses = JSON.parse(readFileSync('public/motion/intro/poses.json', 'utf8'));
// Le même calcul, sans le dessin : on relève les places au lieu de peindre.
const debut = source.indexOf('const RAD'), fin = source.indexOf('// Un bord déchiré');
const outils = new Function(source.slice(debut, fin) + '; return { somme, courbe, pose, entre, tourne, borne };')();
const { somme, courbe, pose, entre, tourne } = outils;
function places(P, donnees, premiere) {
  const T = P.temps, J = P.pistes, G = P.gestes[donnees.geste], F = donnees.photo, L = donnees.largeur, H = donnees.hauteur, plus = premiere ? T.premiere.insere : 0, g = donnees.grain;
  const V = { L, H, haut: donnees.haut, px: F.cx, py: F.cy, pw: F.w, ph: F.h, gs: g.taille, gx: g.x + g.taille / 2, gy: g.y + g.taille / 2 };
  for (const r of P.regles) { V[r.nom] = Math[r.min ? 'min' : 'max'](...(r.min || r.max).map((t) => somme(t, V))); if (r.plafond) V[r.nom] = Math.min(V[r.nom], somme(r.plafond, V)); }
  const v = (t) => somme(t || {}, V), A = [v(J.petit.depuis.x), v(J.petit.depuis.y)], B = [V.gx, V.gy], sur = (k) => [B[0] + (A[0] - B[0]) * k, B[1] + (A[1] - B[1]) * k];
  const dedans = (k) => { const [x, y] = sur(k), [a, b] = tourne(x - F.cx, y - F.cy, -F.angle); return Math.abs(a) < F.w / 2 && Math.abs(b) < F.h / 2; };
  let recul = 0; if (!dedans(0)) { let lo = 0, hi = 1; for (let i = 0; i < 24; i++) { const m = (lo + hi) / 2; if (dedans(m)) hi = m; else lo = m; } recul = hi; }
  const R = T.premiere.relais, lent = plus ? R.plus : 0, l = R.a - R.de;
  const horloge = (ms) => { if (!plus || ms < T.premiere.a) return ms; if (ms < T.premiere.a + plus) return T.tenue - 1; const t = ms - plus; return t <= R.de ? t : t >= R.a + lent ? t - lent : R.de + ((t - R.de) * l) / (l + lent); };
  return (ms, attente = 0, sortie = 0) => {
    const t = horloge(ms), parti = sortie * v(P.quitter.monte), o = { ms, attente, sortie }; let decouvre = sortie;
    { const h = J.haut, y0 = v(h.bord[0]); o.haut = [y0 + (v(h.bord[1]) - y0) * courbe(h.courbe, (t - h.de) / (h.a - h.de)) - parti]; }
    { const s = J.sol, p = pose(s.poses, t), q = s.fluide; o.sol = p && [L / 2, V.sol + v(p.y) + courbe(q.courbe, (t - q.de) / (q.a - q.de)) * v(q.y) + sortie * v(q.y), P.papiers.sol.pente + p.r]; }
    P.papiers.bandes.forEach((b, i) => { const p = pose(J['bande' + (i + 1)], t), n = J.envol; o['bande' + (i + 1)] = p && [L / 2 + v(p.x), v(b.y) + v(p.y) + courbe(n.courbe, (t - n.de) / (n.a - n.de)) * v(n.bandes) - parti, b.pente * V.pente + p.r, p.e, p.ombre]; });
    o.eclats = null; if (!sortie) for (const [q, z] of J.eclats) if (q <= t + 1) o.eclats = z;
    { const k = J.grand, suite = [...k.entree, ...k.coup, ...k.geste.map(([q, z]) => [q, z && { ...z, d: G.grand, pieds: undefined }])]; let p;
      if (attente) p = { ...pose(suite, T.tenue - 1), ...pose(P.attente.poses, attente % P.attente.boucle) };
      else if (plus && ms > T.premiere.a && ms < T.premiere.a + plus) p = { ...pose(k.entree, T.tenue - 1), ...pose(P.premiere, ms) }; else p = pose(suite, t);
      const cache = p?.plonge ? p : null; let vers = p?.vers ?? 0;
      o.grand = null; o.dessin = null; let bas = 0, la = !!p;
      if (p && sortie) { const z = P.quitter.plonge, e = p.plonge ? sortie / z.part : sortie; if (p.plonge) decouvre = Math.max(0, (sortie - z.part) / (1 - z.part)); la = e < 1; if (cache) vers = Math.max(e, vers); else bas = e * v(P.quitter.grain); }
      if (la) { const x = v(p.x), y = v(p.pieds ?? p.y); o.grand = [x + (V.x2 - x) * vers, y + (V.y2 - y) * vers + bas, p.r || 0, p.ombre || 0, 1 + (V.S2 / V.S - 1) * vers]; o.dessin = p.d; } }
    { let p = !sortie && pose(J.petit.poses, t); o.petit = null; if (p && p.bord && !recul) p = J.petit.poses.find(([, q]) => q && !q.bord)[1]; if (p) { const [x, y] = sur(p.bord ? recul : 0); o.petit = [x, y - (p.sommet || 0) * G.sommet * V.gs, p.r]; } }
    { const p = pose(J.feuille.poses, t), k = entre(J.feuille.bord, t); o.feuille = p && [F.cx + v(p.x), F.cy + v(p.y), F.angle + p.r, p.e, p.ombre]; o.bord = [sortie ? Math.max(k, 0) + decouvre * 1.06 : k]; }
    return o;
  };
}
const etats = [
  { geste: 'photo', largeur: 390, hauteur: 844, haut: 47, photo: { cx: 195, cy: 391, w: 362, h: 350, angle: -1.5 }, grain: { x: 232, y: 470, taille: 152 } },
  { geste: 'sante', largeur: 320, hauteur: 568, haut: 20, photo: { cx: 160, cy: 280, w: 292, h: 160, angle: -1.5 }, grain: { x: 200, y: 80, taille: 112 } },
  { geste: 'drapeau', largeur: 430, hauteur: 932, haut: 59, photo: { cx: 215, cy: 480, w: 330, h: 400, angle: -2 }, grain: { x: 318, y: 120, taille: 96 } }];
const cas = etats.flatMap((donnees) => [false, true].map((premiere) => { const f = places(poses, donnees, premiere), fin = poses.temps.duree + (premiere ? poses.temps.premiere.insere + poses.temps.premiere.relais.plus : 0), images = [];
  for (let ms = 0; ms <= fin; ms += 50) images.push(f(ms));
  for (const a of [500, 1000, 1800, 3000, 5000]) images.push(f(poses.temps.tenue + (premiere ? poses.temps.premiere.insere : 0) - 1, a));
  for (const ms of [200, 480, 690, 750]) for (const s of [0.2, 0.6, 0.95]) images.push(f(ms, 0, s));
  return { donnees, premiere, images }; }));
writeFileSync('mobile/ios/tests/fixtures/intro-places.json', JSON.stringify({ cas }));
console.log(cas.reduce((n, c) => n + c.images.length, 0), 'images');
