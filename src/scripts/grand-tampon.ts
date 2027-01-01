// Le grand tampon : une visite confirmée sur place est tamponnée sous tes yeux, sur une page de passeport (piste B de l'introduction,
// réservée à ce geste-là, décision du 31/12/2026). Les papiers et le tampon sont en stop motion, 12 poses par seconde ; le grain, lui, est redessiné à chaque image (scripts/grain).
// Tout tient dans une seule image SVG.
// La page se pose, l'ombre arrive, le tampon recule de deux poses et frappe : la page descend d'un cran, la vibration part à ce coup-là,
// il se décolle par un bord et laisse la vraie visite. Le papier est ensuite repris par le haut, sur la fiche déjà à jour.
// Un toucher, Échap ou Entrée passe tout de suite à la suite. Mouvement réduit : la page tamponnée, posée, sans rien qui bouge.
// Décoratif pour un lecteur d'écran : le ticket, juste après, annonce la visite.
import { heure, local, longDate } from '../lib/open-status';
import { lirePiste, type Piste } from './grain/moteur';

export interface Visite { cafe: string; lieu: string; /** Instant de la confirmation, dit à l'heure du café. */ quand: number; tz?: string }

/** Le tampon : tracés de l'autocollant « Tamponné ! », redressés. La gomme seule est ajoutée. */
const T = {
  bloc: 'M 306 257.3 C 294 253.1 246.2 235.7 236.5 232 C 222.7 226.8 221 225.7 221 222.2 C 221 219 230.9 195.8 233.5 192.9 C 237.4 188.6 244 190.3 291.5 208.2 C 324.7 220.7 327.4 222 328.8 226 C 329.8 228.9 329.4 230.4 324.3 242.8 C 321.2 250.3 318.4 256.8 318 257.1 C 316.7 258.7 310.2 258.8 306 257.3 Z',
  creux: 'M 313.7 249.7 C 314.2 249 316.4 244.3 318.4 239.2 C 321.6 231.6 322 229.7 321 228.5 C 320.3 227.6 319.2 227 318.6 227 C 318 227 308.7 223.6 298 219.5 C 263.5 206.4 239.6 197.9 238.4 198.3 C 237.8 198.6 235.4 203.4 233 209 C 229.2 218.3 228.9 219.4 230.4 220.5 C 231.2 221.2 239.7 224.5 249.2 228 C 258.7 231.5 276.6 238 289 242.6 C 314.5 251.9 312.4 251.3 313.7 249.7 Z',
  manche: 'M 293.2 203.5 C 288.7 201.6 282.8 199.4 280.1 198.5 C 272.6 196 272.2 194.9 277.4 191.2 C 285.4 185.6 289.1 174.4 287 162 C 284.1 145.2 290.8 135.9 305.7 136 C 323.7 136.1 334.9 150.7 327 163.7 C 325.9 165.4 321.7 169.3 317.5 172.4 C 305.2 181.5 299.5 192.1 301.8 201.3 C 302.4 203.6 302.5 205.7 302.2 206.1 C 301.8 206.5 297.8 205.3 293.2 203.5 Z',
  reflet: 'M 298.6 148 C 300.5 146.3 302.9 145 304 145 C 306.3 145 306.6 142.2 304.4 141.3 C 300.8 139.9 294 145.1 294 149.2 C 294 151.6 294.6 151.4 298.6 148 Z',
  w: 'M 25 96 C 20.2 94.8 18.3 91.7 16.5 82 C 15.6 77.3 14 69 12.9 63.5 C 11.9 58 9.2 43.9 7 32.2 C 1.6 3.7 1.5 4 21.1 4 C 35.6 4 35.7 4 39.3 21.9 C 41.9 34.9 43.3 38.9 44.4 35.9 C 44.6 35.1 46.9 28 49.5 20.2 C 54.5 4.5 55 4 62.8 4 C 70 4 71.1 5.4 76.5 21.8 C 79.3 30.5 81.5 35.8 82.1 35.2 C 82.6 34.7 83.9 28.6 85 21.6 C 87.7 3.7 87.1 4.4 100.9 3.6 C 117.4 2.7 117.9 3.6 114.5 29.8 C 107.1 86.5 106 92.2 102.5 94.5 C 99.3 96.6 85.8 97.5 80.2 96 C 75.1 94.6 74.6 93.9 69.1 76.5 C 63.6 59.5 62.2 57.6 60.5 64.7 C 57.6 77.3 51.6 93.1 49.4 94.6 C 46.5 96.5 30.6 97.4 25 96 Z M 136 96 C 123 92.7 124.4 67.4 137.6 66.8 C 155.6 66 159.3 68.5 159.2 81.1 C 159.1 88.5 157.5 92.6 153.8 94.5 C 150.3 96.3 140.6 97.2 136 96 Z M 131.1 61.3 C 129 59.9 128.8 59.1 129.2 54.3 C 129.8 47.1 132.1 44.3 140.7 40 C 150 35.4 152 33.5 152 29.3 C 152 26.6 151.4 25.7 149.4 24.7 C 145.8 23.1 143.7 24.7 142.2 30.3 C 140.6 35.8 136.3 37.6 127.8 36.4 C 120.5 35.4 118.6 32.5 119.3 23.3 C 120.5 6.5 127.3 2.3 151.5 3.2 C 168.9 3.8 175.6 8.4 178 21.5 C 180.5 34.7 176.4 44.7 165.8 51.5 C 161.2 54.5 158.8 56.7 158.4 58.5 C 157.5 62.1 154.4 63 143.1 63 C 135.7 63 132.8 62.6 131.1 61.3 Z',
};
const POSE = 1000 / 12, L = 390;
const CONTACT = 7, LU = 25, SORTIE = 280; // en poses : le coup, puis la fin de la lecture ; en ms : le papier repris
const COBALT = '#2044B8', ESPRESSO = '#1B1714', MIEL = '#F5C232', PRALINE = '#F3A5BC', CREMA = '#F5EDDA', CLAIR = '#FFFDF7', OMBRE = 'rgba(27,23,20,.17)';
const HAUT_BLOC = 1.3, E = 3.8, AXE = 285.6, BAS = 251.6, GOMME = 27;
const CORPS = 56, INTER = 1.03, LARGE = 300, HAUTEUR = 97; // le nom : corps le plus grand, interligne, place
export const DUREE = Math.round(LU * POSE + SORTIE);

type Etat = { x: number; y: number; r: number; sx?: number; sy?: number };
const sur = (s: string) => s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
const n1 = (v: number) => v.toFixed(1);
/** Hasard rejouable : les manques d'encre tombent toujours aux mêmes endroits, d'une pose à l'autre. */
const hasard = (graine: number) => () => { graine = (graine * 16807) % 2147483647; return graine / 2147483647; };

/** Fond de sécurité d'une page de passeport : deux familles de vagues et une rosace, au filet, comme une impression. */
function guilloche(H: number, trou: [number, number], bord: number) {
  const chemin = (f: (t: number) => [number, number], b: number, pas: number, a = 0) => { let d = ''; for (let t = a; t <= b + 1e-9; t += pas) { const [x, y] = f(t); d += `${d ? 'L' : 'M'}${n1(x)} ${n1(y)}`; } return d; };
  let vagues = '', rose = '';
  for (let y = 8, k = 0; y < H; y += 7, k++) if (y < trou[0] || y > trou[1]) for (const s of [1, -1]) vagues += chemin((x) => [x, y + s * 6.5 * Math.sin((x - 195) / 27 + k * .22 * s)], 366 + bord, 4, 24 - bord);
  const cy = (trou[1] + H - 34) / 2, R = Math.min(104, (H - 40 - trou[1]) / 2 - 6);
  if (R > 40) {
    for (let k = 0; k < 9; k++) rose += `${chemin((t) => { const q = R * (.7 + .29 * Math.cos(12 * t + k * Math.PI * 2 / 9)); return [195 + q * Math.cos(t), cy + q * Math.sin(t)]; }, Math.PI * 2, Math.PI / 120)}Z`;
    for (let k = 0; k < 5; k++) rose += `${chemin((t) => { const q = R * .38 * (.62 + .34 * Math.cos(8 * t + k * Math.PI * 2 / 5)); return [195 + q * Math.cos(t), cy + q * Math.sin(t)]; }, Math.PI * 2, Math.PI / 90)}Z`;
  }
  return `<clipPath id="gt-fond"><path d="M${n1(24 - bord)} 22H${n1(366 + bord)}V${trou[0]}H${n1(24 - bord)}ZM${n1(24 - bord)} ${trou[1]}H${n1(366 + bord)}V${H - 34}H${n1(24 - bord)}Z"/></clipPath>
    <g clip-path="url(#gt-fond)" fill="none" stroke="${COBALT}" stroke-width=".6" stroke-opacity=".27"><path d="${vagues}"/>${rose && `<circle cx="195" cy="${n1(cy)}" r="${R + 5}" fill="${CREMA}" stroke="none"/><path d="${rose}"/>`}</g>`;
}

/** L'encre d'un vrai tampon : elle prend mal par endroits, surtout vers les bords, et le reste. Le cadre et le nom seulement : le petit texte se lit. Un masque : noir, rien n'a pris. */
function manques(x: number, y: number, w: number, h: number) {
  const de = hasard(1212);
  let d = '';
  for (let i = 0; i < 900; i++) {
    const u = de(), v = de(), bord = Math.max(Math.abs(u * 2 - 1) ** 5, Math.abs(v * 2 - 1) ** 3), sec = Math.max(0, 1 - Math.hypot(u - .9, (v - .82) * .7) / .3); // la gomme appuie moins au bord, moins encore dans un coin
    const r = .35 + de() ** 4 * 2.6;
    if (de() > .24 + .4 * bord + .75 * sec) continue;
    for (let k = 0; k < 5; k++) { const t = k / 5 * Math.PI * 2, q = r * (.6 + de() * .7); d += `${k ? 'L' : 'M'}${n1(x + u * w + q * 1.4 * Math.cos(t))} ${n1(y + v * h + q * Math.sin(t))}`; }
    d += 'Z';
  }
  return `<path d="${d}" fill="#000"/>`;
}

function tampon() {
  const g = (d: string, f: string) => `<path d="${d}" fill="${f}"/>`, tour = 'rotate(-20.4 300 200)';
  return `<g data-gt="tampon">
    <path d="M-181 -52C-184 -34 -184 -20 -181 -9C-150 -5.5 -60 -7.5 20 -6.5C90 -6 150 -5 182 -8.5C185 -22 185 -36 181 -52Z" fill="${ESPRESSO}"/>
    <path d="M-172 -46C-174 -34 -174 -24 -172 -16.5C-120 -14 -40 -15.5 30 -15C90 -14.2 140 -14 173 -16C175 -26 175 -36 173 -46Z" fill="${PRALINE}"/>
    <g transform="translate(0 ${-GOMME - 122 * HAUT_BLOC}) scale(${E * .56} ${E * .45}) translate(${-AXE} ${-BAS + 32}) ${tour} translate(-1.9 5.2)">${g(T.manche, ESPRESSO)}${g(T.reflet, CREMA)}</g>
    <g transform="translate(0 ${-GOMME}) scale(${E} ${E * HAUT_BLOC}) translate(${-AXE} ${-BAS})"><g transform="${tour}">${g(T.bloc, ESPRESSO)}${g(T.creux, MIEL)}</g></g>
    <g transform="translate(-60.5 -158) scale(.66)">${g(T.w, COBALT)}</g></g>`;
}

/** Le nom en une, deux ou trois lignes : la coupe qui le laisse le plus gros dans la place de la gomme, entre deux mots seulement. */
export function lignes(nom: string) {
  const mots = nom.trim().split(/\s+/), tient = (l: string[]) => Math.min(CORPS, HAUTEUR / (l.length * INTER), LARGE / (Math.max(...l.map((x) => x.length)) * .76));
  let mieux = [mots.join(' ')];
  const une = mieux;
  for (let i = 1; i < mots.length; i++) {
    const a = mots.slice(0, i).join(' '), essais = [[a, mots.slice(i).join(' ')]];
    for (let j = i + 1; j < mots.length; j++) essais.push([a, mots.slice(i, j).join(' '), mots.slice(j).join(' ')]);
    for (const l of essais) if (tient(l) > tient(mieux) + .5) mieux = l;
  }
  return tient(une) > tient(mieux) * .8 ? une : mieux; // à peine plus petit, un nom d'une ligne remplit le cadre au lieu d'en laisser la moitié vide
}

type Moteur = typeof import('./grain/lecteur');
let moteur: Moteur | null = null;
/** Le tampon reparti, le grain surgit de derrière la carte, bras levés, et retombe dessus. En ms depuis ce moment-là : hauteur (en tailles de grain), et instant de son geste. */
const JOIE = CONTACT + 6, MONTE: Piste = [[0, 1.02], [170, -.2], [370, 0, 1]], FETE: Piste = [[0, 150], [170, 334], [370, 520], [840, 1070]];
/** Dès que la feuille « Ma visite » s'ouvre : au comptoir, sur un réseau lent, le grain est là quand le tampon frappe. */
export const preparer = () => { void import('./grain/lecteur').then((m) => { moteur = m; }, () => {}); };

/** Joue le tampon par-dessus la fiche. La promesse se tient quand le papier est reparti (ou qu'on est passé). */
export function frapper(v: Visite, { onContact, onLever }: { onContact?: () => void; /** Le papier commence à se lever : ce qui attend dessous se découvre. */ onLever?: () => void } = {}): Promise<void> {
  const calme = matchMedia('(prefers-reduced-motion: reduce)').matches;
  const { day, min } = local(new Date(v.quand), v.tz);
  const hote = document.createElement('div');
  hote.className = 'grand-tampon';
  hote.dataset.moment = '';
  hote.setAttribute('aria-hidden', 'true');
  // La page remplit l'écran ; tout se dessine dans une colonne de 390, au milieu, et le fond va jusqu'aux bords.
  const vw = innerWidth, vh = innerHeight, telephone = vw < 560;
  const k = telephone ? vw / L : Math.min(1.5, vh / 620, vw / L), H = vh / k, bord = Math.max(0, (vw / k - L) / 2); // ce que la page a de plus, de chaque côté
  const cy = Math.max(320, H * .47), y0 = cy - 122, y1 = cy + 122, xg = 44, YC = cy + 114; // la carte vierge ; la ligne où la gomme touche
  const b = 8; // elle déborde un peu : le cran du choc ne découvre rien
  const G = Math.round(Math.min(186, y0 - 14)); // le grain, debout sur le bord de la carte
  const nom = lignes(v.cafe.toLocaleUpperCase('fr'));
  hote.innerHTML = `<svg viewBox="${n1(-bord)} 0 ${n1(L + 2 * bord)} ${n1(H)}" width="${n1(vw)}" height="${n1(H * k)}" focusable="false">
    <defs><mask id="gt-encre" maskUnits="userSpaceOnUse" x="0" y="${n1(y0 - 20)}" width="${L}" height="284"><rect x="0" y="${n1(y0 - 20)}" width="${L}" height="284" fill="#fff"/>${manques(22, cy - 106, 346, 212)}</mask>
      <clipPath id="gt-vu"><path data-gt="vu" d=""/></clipPath><clipPath id="gt-bord"><rect x="-999" y="-999" width="3000" height="${n1(999 + y0)}"/></clipPath></defs>
    <g data-gt="page">
      <rect data-gt="dessous" x="${n1(9 - bord)}" y="14" width="${n1(L + 2 * bord)}" height="${n1(H)}" fill="${OMBRE}"/>
      <rect x="${n1(-b - bord)}" y="${-b}" width="${n1(L + 2 * (b + bord))}" height="${n1(H + 2 * b)}" fill="${CREMA}"/>
      ${guilloche(H, [y0 - 34, y1 + 34], bord)}
      <g fill="none" stroke="${COBALT}" stroke-width="2.5"><path d="M14 ${n1(y0 - 9)}v-11h22M376 ${n1(y0 - 9)}v-11h-22M14 ${n1(y1 + 9)}v11h22M376 ${n1(y1 + 9)}v11h-22"/></g>
      <text x="195" y="${n1(H - 12)}" text-anchor="middle" font-family="var(--font-display)" font-size="11" letter-spacing="1.5" fill="${COBALT}">PASSEPORT</text>
      <path d="M12 ${n1(y0 + 2)}L377 ${n1(y0 - 2)}L379 ${n1(y1)}L14 ${n1(y1 + 3)}Z" fill="${CLAIR}"/>
    </g>
    <g data-gt="encre" clip-path="url(#gt-vu)"><g transform="rotate(-3.2 195 ${n1(cy)})" fill="${COBALT}" font-family="var(--font-ui)">
      <g mask="url(#gt-encre)"><g fill="none" stroke="${COBALT}" transform="translate(195 ${n1(cy)})"><path stroke-width="4.6" d="M-155 -101C-60 -103 70 -102 156 -100Q169 -99 169 -86C171 -30 170 40 169 87Q168 100 155 101C60 103 -70 102 -157 100Q-169 99 -169 86C-171 30 -170 -40 -169 -88Q-168 -101 -155 -101Z"/><path stroke-width="1.3" d="M-153 -94C-60 -96 70 -95 154 -93Q162 -92 162 -84C163 -30 163 40 162 85Q161 94 153 94C60 96 -70 95 -154 93Q-162 92 -162 84C-163 30 -163 -40 -162 -86Q-161 -94 -153 -94Z"/></g>
      <path d="M${xg} ${n1(cy - 63)}L346 ${n1(cy - 64)}v2.4L${xg} ${n1(cy - 60.4)}Z"/>
      ${nom.map((l) => `<text data-gt="nom" x="${xg}" font-family="var(--font-display)" font-size="${CORPS}">${sur(l)}</text>`).join('')}</g>
      <text x="${xg}" y="${n1(cy - 73)}" font-size="12.5" font-weight="800" letter-spacing="1.6">VISITE CONFIRMÉE</text>
      <text x="346" y="${n1(cy - 73)}" font-size="14" font-weight="800" text-anchor="end">${sur(heure(min))}</text>
      ${[v.lieu, longDate(day)].map((l) => `<text data-gt="suite" x="${xg}" font-size="16" font-weight="700">${sur(l)}</text>`).join('')}
    </g></g>
    <g data-gt="grain"><g></g></g>
    <path data-gt="ombre" d="M-186 -21C-150 -31 -70 -30 20 -32C92 -34 160 -31 184 -23C191 -8 189 12 185 22C140 32 40 30 -60 33C-120 34 -164 32 -184 25C-191 8 -191 -8 -186 -21Z" fill="${OMBRE}"/>
    ${tampon()}</svg>`;
  document.body.appendChild(hote);
  if ('showPopover' in hote) { hote.popover = 'manual'; hote.showPopover(); } // au-dessus de la feuille « Ma visite », qui se referme dessous
  const de = (q: string) => hote.querySelector<SVGGraphicsElement>(`[data-gt="${q}"]`)!, svg = hote.querySelector('svg')!;
  const page = de('page'), dessous = de('dessous'), encre = de('encre'), vu = de('vu'), grain = de('grain'), ombre = de('ombre'), bloc = de('tampon');
  // Le nom prend toute la largeur de la carte, sans la dépasser ; le bloc entier reste au milieu de ce que la gomme imprime.
  const noms = [...hote.querySelectorAll<SVGTextElement>('[data-gt="nom"]')], taille = Math.min(CORPS, HAUTEUR / (noms.length * INTER), CORPS * LARGE / Math.max(...noms.map((t) => t.getComputedTextLength())));
  const pas1 = taille * INTER, haut = cy - 58 + (HAUTEUR - noms.length * pas1) / 2;
  noms.forEach((t, i) => { t.setAttribute('font-size', n1(taille)); t.setAttribute('y', n1(haut + taille * .86 + i * pas1)); });
  hote.querySelectorAll('[data-gt="suite"]').forEach((t, i) => t.setAttribute('y', n1(haut + noms.length * pas1 + 21 + i * 20)));

  const vis = (e: Element, oui: boolean) => { (e as SVGElement).style.display = oui ? '' : 'none'; };
  const met = (e: Element, { x, y, r, sx = 1, sy = 1 }: Etat) => e.setAttribute('transform', `translate(${n1(x)} ${n1(y)}) rotate(${n1(r)}) scale(${sx} ${sy})`);
  const POSES: (Etat | null)[] = [
    null, null, { x: 178, y: YC - 118, r: -8.8 }, { x: 186, y: YC - 106, r: -7 }, { x: 190, y: YC - 124, r: -9 }, { x: 193, y: YC - 142, r: -11 }, { x: 194, y: YC - 52, r: -5, sx: .98, sy: 1.06 },
    { x: 195, y: YC + 1, r: 0, sx: 1.06, sy: .88 }, { x: 195, y: YC + 1, r: 0, sx: 1.03, sy: .94 }, { x: 195, y: YC, r: -.7, sx: 1, sy: 1.01 }, { x: 197, y: YC - 11, r: 3.1, sx: .985, sy: 1.045 },
  ];
  const OMBRES: ([number, number, number] | null)[] = [null, [150, YC + 26, .42], [200, YC + 24, .86], [212, YC + 22, 1], [206, YC + 20, .94], [204, YC + 18, .86], [199, YC + 2, .97], [197, YC - 25, 1.04], [196, YC - 26, 1.01], [196, YC - 26, 1.01], [198, YC - 27, .98]];
  const yg = y0 + 13, xgr = 288;

  function dessiner(n: number) {
    const c = n - CONTACT;
    met(page, n === 0 ? { x: -14, y: H * .34, r: 3 } : n === 1 ? { x: 9, y: -15, r: 1.6 } : { x: [2, -2, 1][c] ?? 0, y: [7, -3, 1][c] ?? 0, r: 0 });
    vis(dessous, n < 2);
    // Le tampon : ses poses, puis il s'en va par le haut en trois.
    const part = c - 4, p = POSES[n] ?? (part >= 0 && part < 3 ? { x: 200 + part * 5, y: YC - [84, 262, 520][part], r: 4.4 + part * 1.4, sy: 1.03 } : null);
    vis(bloc, !!p); if (p) met(bloc, p);
    const o = OMBRES[n]; vis(ombre, !!o); if (o) met(ombre, { x: o[0], y: o[1], r: 0, sx: o[2], sy: o[2] });
    // L'empreinte n'apparaît que sous la tranche déjà soulevée : jamais avant le coup, jamais au travers du bloc.
    vis(encre, c >= 3);
    if (c >= 3) { const y = (x: number) => (p ? p.y - 22 + Math.tan(p.r * Math.PI / 180) * (x - p.x) : -50); vu.setAttribute('d', `M-9 ${n1(y(-9))}L399 ${n1(y(399))}V${n1(H)}H-9Z`); }
  }

  let toile: ReturnType<Moteur['feuille']> | null = null;
  if (!moteur) preparer();
  /** Le grain, `ms` après son entrée : il monte derrière la carte, passe son bord, retombe dessus. */
  function feter(ms: number) {
    vis(grain, ms >= 0 && !!moteur);
    if (ms < 0 || !moteur) return;
    if (!toile) { toile = moteur.feuille(grain.firstElementChild as SVGElement, true); toile.svg.style.cssText = 'overflow:visible'; for (const [k, v] of [['width', G], ['height', G]]) toile.svg.setAttribute(String(k), String(v)); }
    const h = lirePiste(MONTE, ms), sy = lirePiste([[0, 1.05], [170, 1.05], [370, .92, 1], [470, 1.02], [560, 1]], ms);
    if (ms < 150) grain.setAttribute('clip-path', 'url(#gt-bord)'); else grain.removeAttribute('clip-path');
    grain.firstElementChild!.setAttribute('transform', `translate(${xgr} ${n1(yg + h * G)}) scale(${(1 / sy).toFixed(3)} ${sy.toFixed(3)}) translate(${n1(-G / 2)} ${n1(-G * .94)})`);
    toile.dessiner(moteur.image('celebrate', lirePiste(FETE, ms)));
  }

  return new Promise((fini) => {
    let dernier = -1, coup = false, image = 0, minuteur = 0, parti = false;
    const ecoute = new AbortController();
    const contact = () => { if (!coup) { coup = true; onContact?.(); } };
    const fin = () => { cancelAnimationFrame(image); clearTimeout(minuteur); ecoute.abort(); hote.remove(); fini(); };
    const sortir = async (ms: number) => {
      if (parti) return;
      parti = true; cancelAnimationFrame(image); clearTimeout(minuteur);
      contact(); // passer avant le coup : la visite est bien tamponnée, la vibration le dit
      hote.style.pointerEvents = 'none'; // la fiche est déjà dessous, utilisable
      hote.dataset.leve = ''; onLever?.(); // le ticket, posé dessous, compte son total (CafeActions.astro)
      if (!calme && ms) await svg.animate({ translate: ['0 0', '0 -104%'] }, { duration: ms, easing: 'cubic-bezier(.5, 0, .9, .4)', fill: 'forwards' }).finished.catch(() => {});
      fin();
    };
    const touche = (e: KeyboardEvent) => { if (e.key !== 'Escape' && e.key !== 'Enter' && e.key !== ' ') return; e.preventDefault(); e.stopPropagation(); void sortir(150); };
    addEventListener('keydown', touche, { capture: true, signal: ecoute.signal });
    addEventListener('resize', () => { if (innerWidth !== vw || (!telephone && innerHeight > vh)) void sortir(0); }, { signal: ecoute.signal }); // téléphone tourné : la page n'a plus sa taille
    document.addEventListener('astro:before-swap', () => void sortir(0), { signal: ecoute.signal }); // retour en arrière : il ne reste pas sur l'écran d'avant
    hote.addEventListener('click', () => void sortir(150));
    if (calme) { dessiner(LU); feter(2000); contact(); minuteur = window.setTimeout(() => void sortir(0), 1400); return; }
    dessiner(0); feter(-1);
    let t0 = 0;
    const pas = (t: number) => {
      t0 ||= t;
      const n = Math.floor((t - t0) / POSE);
      if (n !== dernier) { dernier = n; if (n < LU) dessiner(n); if (n >= CONTACT) contact(); }
      feter(t - t0 - JOIE * POSE);
      if (n >= LU) return void sortir(SORTIE);
      image = requestAnimationFrame(pas);
    };
    image = requestAnimationFrame(pas);
    // Page passée en arrière-plan : plus aucune image, la suite (stickers, ticket) ne doit pas attendre pour autant.
    minuteur = window.setTimeout(() => void sortir(0), DUREE + 1500);
  });
}
