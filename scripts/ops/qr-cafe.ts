// Supports imprimables avec le QR « tampon » d'un café de Liège.
// Usage : npx tsx scripts/ops/qr-cafe.ts <slug> [<slug>…] [--all] [--out <dossier>] [--format a6|vitrine|comptoir]
//   a6 (défaut) : chevalet A6, <slug>.svg. vitrine (rond 110 mm) / comptoir (90 × 98 mm) : stickers Check-in V2,
//   <slug>-<format>.svg + .pdf à 100 %, depuis --kit <dossier du kit wheres-coffee-qr-v2> (templates/ + manifest.json).
// Le QR encode https://wheres.coffee/fr/belgique/liege/<slug>/?scan=1 (ne pas changer : codes déjà imprimés).
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { inArray } from 'drizzle-orm';
import { encode } from 'uqr';
import { getDb } from '../../src/db/client';
import { cafes as fiches } from '../../src/db/schema';
import { LISTED_STATUS } from '../../src/domain/cafes';
import { connect } from './_cli';

const USAGE = 'qr-cafe <slug> [<slug>…] [--all] [--out <dossier>] [--format a6|vitrine|comptoir --kit <dossier>] [--env prod|dev]';
const ROOT = path.resolve(import.meta.dirname, '../..');
const PAPIER = '#F5EDDA', ENCRE = '#1B1714', ORANGE = '#B8381F'; // Crema, Espresso, Tomate texte (petit corps sur papier)
const W = 105, H = 148, MARGE = 7, LARGEUR_UTILE = W - 2 * MARGE;

const lire = (p: string) => readFileSync(path.join(ROOT, p));
const b64 = (p: string) => lire(p).toString('base64');
const xml = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

// shortcut: largeur des glyphes estimée (Anton capitales ≈ 0,56 em (M, W larges), Inter ≈ 0,56 em) faute de métriques ; marge prudente, vérifier à l'œil un nom très large.
const ANTON_EM = 0.56, INTER_EM = 0.56;
const ANTON_FACE = `@font-face { font-family: 'Anton'; src: url(data:font/woff2;base64,${b64('public/fonts/anton-latin.woff2')}) format('woff2'); }`;

/** Coupe les mots en n lignes en minimisant la ligne la plus longue (force brute, les noms font < 10 mots). */
function couper(mots: string[], n: number): string[] {
  if (n === 1 || mots.length <= 1) return [mots.join(' ')];
  let meilleur: string[] = [mots.join(' ')];
  for (let i = 1; i < mots.length; i++) {
    const essai = [mots.slice(0, i).join(' '), ...couper(mots.slice(i), n - 1)];
    if (Math.max(...essai.map((l) => l.length)) < Math.max(...meilleur.map((l) => l.length))) meilleur = essai;
  }
  return meilleur;
}

/** Nom en Anton : choisit le nombre de lignes (1 à 3) qui donne le plus gros corps tenant dans la bande. */
function titre(nom: string, haut: number, bas: number): string {
  const mots = nom.toLocaleUpperCase('fr').split(/\s+/);
  const bande = bas - haut;
  let lignes = [nom], taille = 0;
  for (let n = 1; n <= Math.min(3, mots.length); n++) {
    const l = couper(mots, n);
    const t = Math.min(20, LARGEUR_UTILE / (Math.max(...l.map((x) => x.length)) * ANTON_EM), bande / (n * 1.05));
    if (t > taille) { taille = t; lignes = l; }
  }
  const interligne = taille * 1.05, capitale = taille * 0.86; // Anton : hauteur de capitale ≈ 0,86 em
  const y0 = haut + (bande - (interligne * (lignes.length - 1) + capitale)) / 2 + capitale;
  return lignes.map((l, i) => `<text x="${W / 2}" y="${(y0 + i * interligne).toFixed(2)}" font-size="${taille.toFixed(2)}" class="anton" fill="${ENCRE}">${xml(l)}</text>`).join('\n  ');
}

const urlScan = (slug: string) => `https://wheres.coffee/fr/belgique/liege/${slug}/?scan=1`;
const matrice = (url: string) => encode(url, { ecc: 'Q', border: 0 });

/** QR en un seul path (1 unité = 1 module), zone calme de 4 modules sur fond blanc. */
function qr(url: string, x: number, y: number, cote: number, encre = ENCRE, cadre = true): string {
  const { data, size } = matrice(url);
  const total = size + 8, m = cote / total;
  let d = '';
  data.forEach((ligne, r) => ligne.forEach((noir, c) => { if (noir) d += `M${c + 4} ${r + 4}h1v1h-1z`; }));
  return `<rect x="${x}" y="${y}" width="${cote}" height="${cote}" fill="#FFFFFF"${cadre ? ` stroke="${ENCRE}" stroke-width="0.3"` : ''}/>
  <path id="qr-code" transform="translate(${x} ${y}) scale(${m})" fill="${encre}" shape-rendering="crispEdges" d="${d}"/>`;
}

/** Logo principal du kit (WHERE’S / COFFEE? et le grain) imbriqué en <svg> positionné. */
function logo(x: number, y: number, largeur: number): string {
  const src = lire('public/brand/logos/logo-primary.svg').toString().replace(/<title>.*?<\/title>/, '');
  const [, , vw, vh] = src.match(/viewBox="([^"]+)"/)![1].split(/\s+/).map(Number);
  return src.replace(/^<svg[^>]*>/, `<svg x="${(x).toFixed(2)}" y="${y}" width="${largeur}" height="${(largeur * vh / vw).toFixed(2)}" viewBox="0 0 ${vw} ${vh}">`);
}

function chevalet(c: { slug: string; nom: string }): string {
  const url = urlScan(c.slug);
  const court = `wheres.coffee/fr/belgique/liege/${c.slug}`;
  const tailleUrl = Math.min(3, LARGEUR_UTILE / (court.length * INTER_EM));
  const logoL = 34, cote = 56; // logo 600 × 440 : 34 mm de large tiennent au-dessus du filet (y = 34)
  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="${W}mm" height="${H}mm" viewBox="0 0 ${W} ${H}">
  <title>${xml(c.nom)} — Where’s Coffee?</title>
  <style>
    ${ANTON_FACE}
    @font-face { font-family: 'Inter'; font-weight: 100 900; src: url(data:font/woff2;base64,${b64('public/fonts/inter-latin-wght.woff2')}) format('woff2'); }
    text { text-anchor: middle; }
    .anton { font-family: 'Anton', Impact, sans-serif; }
    .inter { font-family: 'Inter', Helvetica, Arial, sans-serif; }
  </style>
  <rect width="${W}" height="${H}" fill="${PAPIER}"/>
  <rect x="4" y="4" width="${W - 8}" height="${H - 8}" fill="none" stroke="${ENCRE}" stroke-width="0.3"/>
  ${logo((W - logoL) / 2, 9, logoL)}
  <line x1="${MARGE}" y1="34" x2="${W - MARGE}" y2="34" stroke="${ENCRE}" stroke-width="0.3"/>
  ${titre(c.nom, 37, 63)}
  ${qr(url, (W - cote) / 2, 66, cote)}
  <text x="${W / 2}" y="130" font-size="7" class="anton" fill="${ENCRE}">SCANNEZ POUR TAMPONNER</text>
  <text x="${W / 2}" y="137" font-size="7" class="anton" fill="${ORANGE}">VOTRE PASSEPORT</text>
  <text x="${W / 2}" y="141.6" font-size="${tailleUrl.toFixed(2)}" font-weight="500" class="inter" fill="${ENCRE}">${xml(court)}</text>
</svg>
`;
}

type Gabarit = { id: string; widthMm: number; heightMm: number; cutPath: string; file: string;
  qrSlot: { x: number; y: number; size: number };
  cafeName: { x: number; baselineY: number; maxWidth: number; fontSize: number; minFontSize: number; color: string } };

/** Retire l'élément <g id="…"> (groupes imbriqués compris) du SVG du kit. */
function retirerGroupe(svg: string, id: string): string {
  const debut = svg.search(new RegExp(`<g\\s+id="${id}"\\s*>`));
  if (debut < 0) throw new Error(`groupe ${id} absent du gabarit`);
  const re = /<g[\s>]|<\/g>/g; re.lastIndex = debut + 2;
  for (let prof = 1, m; (m = re.exec(svg)); ) if ((prof += m[0] === '</g>' ? -1 : 1) === 0) return svg.slice(0, debut) + svg.slice(re.lastIndex);
  throw new Error(`groupe ${id} non fermé`);
}

/** Sticker V2 : gabarit du kit, QR noir pur plein slot, nom du café en Anton, contour de découpe sur son calque. */
function sticker(c: { slug: string; nom: string }, g: Gabarit, kit: string): string {
  const { qrSlot: q, cafeName: n } = g;
  const nom = c.nom.toLocaleUpperCase('fr');
  const taille = Math.min(n.fontSize, n.maxWidth / (nom.length * ANTON_EM));
  if (taille < n.minFontSize) console.warn(`⚠ ${c.slug} : nom en ${taille.toFixed(1)} < minimum ${n.minFontSize} du manifeste, vérifier à l'œil`);
  let svg = readFileSync(path.join(kit, g.file), 'utf8');
  svg = retirerGroupe(retirerGroupe(svg, 'qr-placeholder'), 'cafe-name-placeholder');
  svg = svg.replace(/<g\s+id="qr-payload"\s*\/>/, `<g id="qr-payload">${qr(urlScan(c.slug), q.x, q.y, q.size, '#000000', false)}</g>`)
    .replace(/<g\s+id="cafe-name-payload"\s*\/>/, `<g id="cafe-name-payload"><text x="${n.x}" y="${n.baselineY}" font-size="${taille.toFixed(2)}" text-anchor="middle" font-family="Anton, Impact, sans-serif" fill="${n.color}">${xml(nom)}</text></g>`)
    .replace(/<title[^>]*>[\s\S]*?<\/title>/, `<title>${xml(c.nom)} — Where’s Coffee? (${g.id})</title><style>${ANTON_FACE}</style>`)
    .replace(/<\/svg>\s*$/, `  <!-- Calque de découpe : ton direct « CutContour » (magenta 100 %), trait seul, ne pas imprimer -->
  <g id="cut"><path d="${g.cutPath}" fill="none" stroke="#FF00FF" stroke-width="2.5"/></g>
</svg>
`);
  verifier(svg, c.slug, g);
  return svg;
}

/** Auto-contrôle : pas de démo, QR relu = matrice uqr de la vraie URL, calque de découpe = cutPath. */
function verifier(svg: string, slug: string, g: Gabarit) {
  const ko = (m: string) => { throw new Error(`✗ ${slug}-${g.id} : ${m}`); };
  if (/example\.invalid|qr-placeholder|cafe-name-placeholder/.test(svg)) ko('reste du QR/nom de démo');
  const { data, size } = matrice(urlScan(slug));
  const d = svg.match(/<g id="qr-payload">[\s\S]*?<path id="qr-code"[^>]* d="([^"]*)"/)?.[1] ?? ko('QR absent');
  const lu = new Set([...d!.matchAll(/M(\d+) (\d+)/g)].map(([, x, y]) => `${+y - 4},${+x - 4}`));
  const attendu = data.flatMap((l, r) => l.flatMap((noir, col) => (noir ? [`${r},${col}`] : [])));
  if (lu.size !== attendu.length || !attendu.every((k) => lu.has(k)) || size < 21) ko('QR ≠ URL attendue');
  if (!svg.includes(`<g id="cut"><path d="${g.cutPath}" fill="none"`) || /<g id="cut"><rect/.test(svg)) ko('contour de découpe absent');
}

const { values, positionals } = parseArgs({ options: { all: { type: 'boolean' }, out: { type: 'string', default: 'dist-print/qr/' }, format: { type: 'string', default: 'a6' }, kit: { type: 'string', default: 'print/checkin-v2' }, env: { type: 'string', default: 'prod' }, help: { type: 'boolean' } }, allowPositionals: true });
if (values.help || (!values.all && positionals.length === 0)) { console.log(USAGE); process.exit(values.help ? 0 : 2); }

// Lecture seule. La base en ligne par défaut : un QR s'imprime pour un vrai café, avec son nom du moment.
if (values.env !== 'dev' && values.env !== 'prod') { console.error('✗ --env dev|prod'); process.exit(2); }
const base = await connect(values.env, { lecture: true });
const cafes: { slug: string; nom: string }[] = await getDb(base.env).select({ slug: fiches.slug, nom: fiches.name }).from(fiches).where(inArray(fiches.status, [...LISTED_STATUS])).orderBy(fiches.slug);
await base.dispose();
const inconnus = positionals.filter((s) => !cafes.some((c) => c.slug === s));
if (inconnus.length) { console.error(`✗ café absent du guide : ${inconnus.join(', ')}`); process.exit(1); }

const choisis = values.all ? cafes : positionals.map((s) => cafes.find((c) => c.slug === s)!);
mkdirSync(values.out!, { recursive: true });
if (values.format === 'a6') {
  for (const c of choisis) {
    const f = path.join(values.out!, `${c.slug}.svg`);
    writeFileSync(f, chevalet(c));
    console.log(`✓ ${f}`);
  }
} else {
  if (!values.kit) { console.error('✗ --kit <dossier wheres-coffee-qr-v2> requis pour vitrine/comptoir'); process.exit(2); }
  const g: Gabarit | undefined = JSON.parse(readFileSync(path.join(values.kit, 'templates/manifest.json'), 'utf8')).templates.find((t: Gabarit) => t.id === values.format);
  if (!g) { console.error(`✗ format inconnu : ${values.format} (a6|vitrine|comptoir)`); process.exit(2); }
  const { chromium } = await import('playwright');
  const navigateur = await chromium.launch();
  const page = await navigateur.newPage();
  try {
    for (const c of choisis) {
      const f = path.join(values.out!, `${c.slug}-${g.id}`);
      const svg = sticker(c, g, values.kit);
      writeFileSync(`${f}.svg`, svg);
      await page.setContent(`<style>@page{margin:0}html,body{margin:0}svg{display:block}</style>${svg.replace(/^<\?xml[^>]*>/, '')}`);
      await page.evaluate(() => document.fonts.ready);
      await page.pdf({ path: `${f}.pdf`, width: `${g.widthMm}mm`, height: `${g.heightMm}mm`, printBackground: true, pageRanges: '1' });
      console.log(`✓ ${f}.svg + .pdf`);
    }
  } finally { await navigateur.close(); }
}
