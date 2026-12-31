// L'introduction « Le grain colle la une ». Une couche posée sur le vrai Accueil, qui ne bouge jamais dessous.
// Tout se lit dans poses.json (temps, places, angles, ordre) : ici, seulement la façon de lire et de dessiner. Aucune dépendance.
//   const partition = await charger('/intro/');
//   const s = creer(hote, donnees, { premiere, geste, partition });   s.pret : promesse, images prêtes
//   s.dessiner(ms, attente) ; s.duree, s.contact, s.tenue ; s.quitter() -> { duree, dessiner(ms) } ; s.retirer()

export async function charger(base) {
  const [poses, logo] = await Promise.all(['poses.json', 'assets/logo.json'].map((f) => fetch(base + f).then((r) => r.json())));
  return { poses, logo, base };
}

const RAD = Math.PI / 180, borne = (x) => Math.min(1, Math.max(0, x));
const somme = (t, v) => { let r = 0; for (const k in t) r += t[k] * (k === 'cte' ? 1 : v[k]); return r; };
const tourne = (x, y, a) => { const c = Math.cos(a * RAD), s = Math.sin(a * RAD); return [x * c - y * s, x * s + y * c]; };
const hasard = (g) => () => { g = (g * 1664525 + 1013904223) >>> 0; return g / 4294967296; };
const courbe = ([a, b, c, d], x) => { if (x <= 0) return 0; if (x >= 1) return 1; let lo = 0, hi = 1, t = x; const z = (p, q) => 3 * (1 - t) ** 2 * t * p + 3 * (1 - t) * t * t * q + t ** 3; for (let i = 0; i < 24; i++) { if (z(a, c) < x) lo = t; else hi = t; t = (lo + hi) / 2; } return z(b, d); };
// La dernière pose atteinte ; ce qu'elle ne dit pas reste celui de la pose d'avant. null : la pièce n'est plus là.
const pose = (piste, t) => { let p = null; for (const [q, v] of piste) { if (q > t + 1) break; p = v && { ...p, ...v }; } return p; };
const entre = (pts, t) => { if (t <= pts[0][0]) return pts[0][1]; for (let i = 1; i < pts.length; i++) if (t < pts[i][0]) { const [a, b] = [pts[i - 1], pts[i]]; return a[1] + (b[1] - a[1]) * (t - a[0]) / (b[0] - a[0]); } return pts.at(-1)[1]; };

// Un bord déchiré, de x0 à x1 autour de y = 0 : l'encre s'arrête ici, la fibre claire dépasse de l'autre côté
function dechire(x0, x1, graine, { dents, fibre }, sens) {
  const h = hasard(graine), a = [], b = []; let v = 0;
  for (let x = x0; x <= x1 + 8; x += 4 + h() * 6) { v = v * 0.82 + (h() - 0.5) * dents; const w = Math.sin(x / 47 + graine) * 2.2 + v; a.push([x, w]); b.push([x + h() * 2, w + sens * (1.2 + h() * fibre)]); }
  return [a, b];
}
const trace = (c, haut, bas = []) => { c.beginPath(); for (const [x, y] of haut) c.lineTo(x, y); for (let i = bas.length; i--;) c.lineTo(...bas[i]); c.closePath(); };
const toile = (w, h, d) => { const t = document.createElement('canvas'); t.width = Math.ceil(w * d); t.height = Math.ceil(h * d); const c = t.getContext('2d'); c.scale(d, d); return [t, c]; };
const pois = (c, x, y, r) => { c.moveTo(x + r, y); c.arc(x, y, r, 0, 7); };
function silhouette(img, w, h, couleur, d = 1) { const [t, c] = toile(w, h, d); c.drawImage(img, 0, 0, w, h); c.globalCompositeOperation = 'source-in'; c.fillStyle = couleur; c.fillRect(0, 0, w, h); return t; }
const image = (u) => new Promise((ok) => { const i = new Image(); i.onload = () => ok(i); i.onerror = () => ok(null); i.src = u; });

export function creer(hote, donnees, { premiere = false, geste = donnees.geste, partition, densite = Math.min(3, globalThis.devicePixelRatio || 1) }) {
  const { poses: P, logo, base } = partition, T = P.temps, J = P.pistes, C = P.couleurs, G = P.gestes[geste], F = donnees.photo, D = P.dessins;
  const L = donnees.largeur, H = donnees.hauteur, d = densite, plus = premiere ? T.premiere.insere : 0;

  // 1. Les places, dans l'ordre des règles
  const V = { L, H, haut: donnees.haut || 0, px: F.cx, py: F.cy, pw: F.w, ph: F.h, gs: donnees.grain.taille, gx: donnees.grain.x + donnees.grain.taille / 2, gy: donnees.grain.y + donnees.grain.taille / 2 };
  for (const r of P.regles) { V[r.nom] = Math[r.min ? 'min' : 'max'](...(r.min || r.max).map((t) => somme(t, V))); if (r.plafond) V[r.nom] = Math.min(V[r.nom], somme(r.plafond, V)); }
  const v = (t) => somme(t || {}, V);

  // 2. Où le petit grain sort de derrière la photo : le point de sa trajectoire qui passe sur le bord
  const A = [v(J.petit.depuis.x), v(J.petit.depuis.y)], B = [V.gx, V.gy], sur = (k) => [B[0] + (A[0] - B[0]) * k, B[1] + (A[1] - B[1]) * k];
  const dedans = (k) => { const [x, y] = sur(k), [a, b] = tourne(x - F.cx, y - F.cy, -F.angle); return Math.abs(a) < F.w / 2 && Math.abs(b) < F.h / 2; };
  let recul = 0; if (!dedans(0)) { let lo = 0, hi = 1; for (let i = 0; i < 24; i++) { const m = (lo + hi) / 2; if (dedans(m)) hi = m; else lo = m; } recul = hi; }

  // 3. Les papiers, dessinés une fois
  const vue = document.createElement('canvas'); vue.width = Math.round(L * d); vue.height = Math.round(H * d); vue.setAttribute('aria-hidden', 'true'); vue.style.cssText = 'position:absolute;inset:0;width:100%;height:100%;pointer-events:none'; hote.append(vue);
  const c = vue.getContext('2d'), M = 40;
  const grandir = L + 2 * M, papierHaut = dechire(-M, L + M, P.papiers.haut.graine, P.papiers.haut, 1);
  const sol = (() => { const p = P.papiers.sol, h = H - V.sol + 2 * M + L * Math.tan(Math.abs(p.pente) * RAD), [t, k] = toile(grandir, h, d), [a, b] = dechire(-M, L + M, p.graine, p, -1), f = [[-M, H], [L + M, H]]; k.translate(M, M);
    k.fillStyle = C.fibre; trace(k, b, f); k.fill(); k.fillStyle = C[p.couleur]; trace(k, a, f); k.fill();
    const q = p.trame; k.fillStyle = C[q.couleur]; k.globalAlpha = q.opacite; k.beginPath(); for (let j = 0; j < q.rangs; j++) for (let x = -M + (j % 2) * q.pas / 2; x < L + M; x += q.pas) pois(k, x, q.depart + j * q.interligne, q.rayon * (1 - j / q.rangs) ** q.force); k.fill();
    return { t, h }; })();
  const bandes = P.papiers.bandes.map((p) => { const K = V.K, h = p.h * K, [t, k] = toile(grandir, h + 2 * M, d); k.translate(M, M + h / 2);
    const [a1, b1] = dechire(-M, L + M, p.graine, P.papiers.haut, -1), [a2, b2] = dechire(-M, L + M, p.graine + 5, P.papiers.haut, 1), en = (l, y) => l.map(([x, z]) => [x, z + y]);
    k.fillStyle = C[p.bord]; trace(k, en(b1, -h / 2), en(b2, h / 2)); k.fill(); k.fillStyle = C[p.papier]; trace(k, en(a1, -h / 2), en(a2, h / 2)); k.fill();
    k.save(); k.translate(L / 2 - p.texte.x * K, -p.texte.y * K); k.scale(K, K); k.fillStyle = C[p.encre];
    for (const l of logo[p.mot]) { k.save(); if (l.coupe) k.clip(new Path2D(l.coupe)); k.fill(new Path2D(l.d), 'evenodd'); k.restore(); } k.restore();
    const s = p.scotch; k.save(); k.translate(L / 2 + s.x * K, s.y * K); k.rotate(s.angle * RAD); k.fillStyle = C.scotch; const w = s.w * K / 2, e = s.h * K / 2, n = 4; k.beginPath(); for (let i = 0; i <= 2 * n; i++) k.lineTo(-w + (i % 2) * 2, -e + i * e / n); for (let i = 2 * n; i >= 0; i--) k.lineTo(w - (i % 2) * 2, -e + i * e / n); k.fill(); k.restore();
    return { t, o: silhouette(t, grandir, h + 2 * M, C.ombre, d), h: h + 2 * M, y: v(p.y), pente: p.pente }; });

  // La feuille du jour : la même photo, en deux encres, au même cadre que celle de la page
  const Q = P.papiers.feuille, bordF = F.bord || 0, feuille = { t: null, o: null, bord: dechire(-F.w / 2 - 6, F.w / 2 + 6, Q.graine, Q, 1) };
  function imprime(img) {
    const [t, k] = toile(F.w, F.h, d); k.fillStyle = C[Q.papier]; k.fillRect(0, 0, F.w, F.h);
    const w = F.w - 2 * bordF, h = F.h - 2 * bordF;
    if (!img) { const s = Q.sansImage; k.fillStyle = C[Q.encre]; k.fillRect(bordF, bordF, w, h); k.fillStyle = C[s.encre]; k.beginPath(); for (let j = 0, y = s.pas / 2; y < F.h; y += s.pas / 2, j++) for (let x = (j % 2 ? 1 : 0.5) * s.pas; x < F.w; x += s.pas) pois(k, x, y, s.rayon); k.fill(); }
    else {
      const W = Math.round(w * d), Z = Math.round(h * d), [u, q] = toile(W, Z, 1), e = Math.max(W / img.width, Z / img.height); q.drawImage(img, (W - img.width * e) / 2, (Z - img.height * e) / 2, img.width * e, img.height * e);
      const px = q.getImageData(0, 0, W, Z), a = px.data, n = W * Z, g = new Float32Array(n), histo = new Uint32Array(256);
      for (let i = 0; i < n; i++) { g[i] = (0.3 * a[4 * i] + 0.59 * a[4 * i + 1] + 0.11 * a[4 * i + 2]); histo[g[i] | 0]++; }
      const seuil = (f) => { let s = 0; for (let i = 0; i < 256; i++) if ((s += histo[i]) >= f * n) return i; return 255; }, lo = seuil(Q.trame.bas), hi = Math.max(lo + 1, seuil(Q.trame.haut));
      let moy = 0; for (let i = 0; i < n; i += 7) moy += borne((g[i] - lo) / (hi - lo)); moy *= 7 / n; const negatif = moy > Q.trame.negatif; if (negatif) moy = 1 - moy; // un dessin au trait sur papier clair s'imprime en négatif
      const gamma = Math.min(Q.trame.gamma[1], Math.max(Q.trame.gamma[0], Math.log(1 - Q.trame.couverture) / Math.log(moy))); // une photo pâle prend plus d'encre : jamais une feuille presque blanche
      const enc = [1, 3, 5].map((i) => parseInt(C[Q.encre].slice(i, i + 2), 16)), pap = [1, 3, 5].map((i) => parseInt(C[Q.papier].slice(i, i + 2), 16)), pas = Q.trame.pas * d, ca = Math.cos(Q.trame.angle * RAD) * 2 * Math.PI / pas, sa = Math.sin(Q.trame.angle * RAD) * 2 * Math.PI / pas;
      for (let y = 0, i = 0; y < Z; y++) for (let x = 0; x < W; x++, i++) { const brut = borne((g[i] - lo) / (hi - lo)), clair = (negatif ? 1 - brut : brut) ** gamma, s = (Math.cos(x * ca + y * sa) + Math.cos(y * ca - x * sa)) / 4 + 0.5, m = borne((s - clair) * pas / 3 + 0.5); for (let j = 0; j < 3; j++) a[4 * i + j] = pap[j] + (enc[j] - pap[j]) * m; }
      q.putImageData(px, 0, 0); k.drawImage(u, bordF, bordF, w, h);
    }
    feuille.t = t; feuille.o = silhouette(t, F.w, F.h, C.ombre, 1);
  }

  // 4. Les dessins officiels
  const noms = new Set([G.grand, G.plonge || G.grand, 'fete3', 'lookout', ...(premiere ? P.premiere.map((p) => p[1].d) : [])]), grains = {};
  const prend = async (n, u, w) => { const i = await image(u); if (i) grains[n] = { t: i, o: silhouette(i, w, w, C.ombre) }; };
  const pret = Promise.all([prend('petit', `${base}assets/petit/${G.petit}.png`, D.petitCase), ...[...noms].map((n) => prend(n, `${base}assets/grain/${n}.webp`, D.case * 2)), F.image ? image(F.image).then(imprime) : imprime(null)]);
  if (!premiere) pret.then(() => prend('orient', `${base}assets/grain/orient.webp`, D.case * 2)); // seulement pour une longue attente

  // 5. Une image
  const pose_ = (ombre, o, dessin) => { if (o) { c.save(); c.translate(o * P.ombre.x, o * P.ombre.y); dessin(ombre); c.restore(); } };
  function grain(p) { // grand : posé par ses pieds, ou par son centre
    const g = grains[p.d]; if (!g) return; const S = V.S, k = S / D.petitCase, w = D.case * k, r = D.reserve * k, pied = p.pieds !== undefined, x = v(p.x), y = pied ? v(p.pieds) : v(p.y), dy = pied ? D.pied * k : S / 2;
    const f = (i) => { c.save(); c.translate(x, y); c.rotate((p.r || 0) * RAD); c.drawImage(i, -S / 2 - r, -dy - r, w, w); c.restore(); }; pose_(g.o, p.ombre, f); f(g.t);
  }
  function petit(p) {
    const g = grains.petit; if (!g) return;
    if (!p.sommet && !p.r && !p.bord) { const e = globalThis.devicePixelRatio || 1, n = (z) => Math.round(z * e) / e, x = n(donnees.grain.x), y = n(donnees.grain.y); c.drawImage(g.t, x, y, n(donnees.grain.x + V.gs) - x, n(donnees.grain.y + V.gs) - y); return; } // au repos : calé sur la même grille que l'image de la page
    const k = p.bord ? recul : 0, s = (p.sommet || 0) * G.sommet * V.gs, [x, y] = sur(k);
    c.save(); c.translate(x, y - s); c.rotate(p.r * RAD); c.drawImage(g.t, -V.gs / 2, -V.gs / 2, V.gs, V.gs); c.restore();
  }
  function laFeuille(p, bord, dy = 0) { // bord : part de la feuille déjà découverte, de bas en haut
    if (!feuille.t || bord >= 1.05) return; const w = F.w / 2, h = F.h / 2, yb = h + Q.deborde - bord * (F.h + Q.deborde + 6), [a, b] = feuille.bord, en = (l) => l.map(([x, y]) => [x, y + yb]);
    const base_ = () => { c.translate(F.cx + v(p.x), F.cy + v(p.y) + dy); c.rotate((F.angle + p.r) * RAD); c.scale(p.e, p.e); };
    const forme = (l, plein) => { trace(c, [[w, -h], [-w, -h], ...en(l).map(([x, y]) => [Math.max(-w, Math.min(w, x)), Math.max(-h, y)])]); if (plein) { c.fillStyle = plein; c.fill(); } };
    if (p.ombre) { c.save(); c.translate(p.ombre * P.ombre.x, p.ombre * P.ombre.y); base_(); forme(b, C.ombre); c.restore(); }
    c.save(); base_(); forme(b, C[Q.papier]); forme(a); c.clip(); c.drawImage(feuille.t, -w, -h, F.w, F.h);
    if (yb > h) { c.fillStyle = C[Q.papier]; c.fillRect(-w, h, F.w, yb - h + 12); } c.restore();
  }
  function eclats(etat) { const q = P.papiers.eclats, w = F.w / 2, h = F.h / 2, loin = etat === 'loin'; c.save(); c.translate(F.cx, F.cy); c.rotate(F.angle * RAD); c.fillStyle = C[q.couleur];
    for (const [sx, sy] of q.coins) for (const e of [-1, 0, 1]) { const n = e ? q.court : q.long, r0 = loin ? n + 3 : 0, r1 = loin ? n + q.loin : n, [w0, w1] = loin ? q.largeur.map((x) => x * 0.65) : q.largeur; c.save(); c.translate(sx * (w - q.rentre) + e * q.ecart, sy * (h + q.sort)); c.rotate(Math.atan2(sy, sx * 0.3 + e * q.eventail)); c.beginPath(); c.moveTo(r0, -w0); c.lineTo(r1, -w1); c.lineTo(r1 + 2, w1); c.lineTo(r0, w0); c.fill(); c.restore(); }
    c.restore(); }

  function image_(t, tIntro, attente, sortie) { // t : temps de la partition ; sortie : de 0 à 1 quand on touche l'écran
    c.setTransform(d, 0, 0, d, 0, 0); c.clearRect(0, 0, L, H); if (t >= T.duree - 1 || sortie >= 1) return;
    const parti = sortie * v(P.quitter.monte); let decouvre = sortie;
    { const h = J.haut, k = courbe(h.courbe, (t - h.de) / (h.a - h.de)), y0 = v(h.bord[0]), y = y0 + (v(h.bord[1]) - y0) * k - parti; // le papier crème
      if (y > -20) { const [a, b] = papierHaut, en = (l, o = 0) => l.map(([x, z]) => [x + o * P.ombre.x, z + y + o * P.ombre.y]), f = [[-M, -M], [L + M, -M]]; if (y < H) { c.fillStyle = C.ombre; trace(c, f, en(b, P.papiers.haut.ombre)); c.fill(); c.fillStyle = C.fibreSurClair; trace(c, f, en(b)); c.fill(); } c.fillStyle = C.crema; trace(c, f, en(a)); c.fill(); } }
    { const s = J.sol, p = pose(s.poses, t), q = s.fluide; if (p) { const y = V.sol + v(p.y) + courbe(q.courbe, (t - q.de) / (q.a - q.de)) * v(q.y) + sortie * v(q.y); if (y < H + M) { c.save(); c.translate(L / 2, y); c.rotate((P.papiers.sol.pente + p.r) * RAD); c.drawImage(sol.t, -L / 2 - M, -M, grandir, sol.h); c.restore(); } } }
    bandes.forEach((b, i) => { const p = pose(J['bande' + (i + 1)], t); if (!p) return; const n = J.envol, x = L / 2 + v(p.x), y = b.y + v(p.y) + courbe(n.courbe, (t - n.de) / (n.a - n.de)) * v(n.bandes) - parti;
      const f = (u) => { c.save(); c.translate(x, y); c.rotate((b.pente * V.pente + p.r) * RAD); c.scale(p.e, p.e); c.drawImage(u, -L / 2 - M, -b.h / 2, grandir, b.h); c.restore(); }; pose_(b.o, p.ombre, f); f(b.t); });
    if (!sortie) { let e = null; for (const [q, z] of J.eclats) if (q <= t + 1) e = z; if (e) eclats(e); }
    { const g = J.grand; let p = null; const suite = [...g.entree, ...g.coup, ...g.geste.map(([q, z]) => [q, z && { ...z, d: G.grand, pieds: undefined }])];
      if (attente) { const b = P.attente, z = pose(b.poses, attente % b.boucle); p = { ...pose(suite, T.tenue - 1), ...z }; if (!grains[p.d]) p.d = 'lookout'; }
      else if (plus && tIntro > T.premiere.a && tIntro < T.premiere.a + plus) p = { ...pose(g.entree, T.tenue - 1), ...pose(P.premiere, tIntro) };
      else p = pose(suite, t);
      if (p && p.plonge) p.d = G.plonge || G.grand;
      if (p && sortie) { const z = P.quitter.plonge, e = p.plonge ? sortie / z.part : sortie; if (p.plonge) decouvre = Math.max(0, (sortie - z.part) / (1 - z.part)); if (e < 1) { c.save(); c.translate(0, e * v((p.plonge ? z : P.quitter).grain)); grain(p); c.restore(); } }
      else if (p) grain(p); }
    if (!sortie) { const p = pose(J.petit.poses, t); if (p) petit(p); } // si l'on quitte, la page a déjà rendu le sien
    { const p = pose(J.feuille.poses, t), k = entre(J.feuille.bord, t); if (p) laFeuille(p, sortie ? Math.max(k, 0) + decouvre * 1.06 : k); }
  }
  const partitionne = (ms) => (!plus || ms < T.premiere.a ? ms : ms < T.premiere.a + plus ? T.tenue - 1 : ms - plus);
  let ici = 0, att = 0; const duree = T.duree + plus, contact = T.contact + plus, tenue = T.tenue + plus - 1;
  return { duree, contact, tenue, pret, vibration: T.vibration, places: V,
    dessiner(ms, attente = 0) { ici = ms; att = attente; image_(partitionne(ms), ms, attente, 0); },
    quitter() { const t = ici, a = att; return { duree: T.quitter, dessiner: (ms) => image_(partitionne(t), t, a, Math.max(0.001, borne(ms / T.quitter))) }; },
    retirer() { vue.remove(); } };
}
