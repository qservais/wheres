// Chevalet A6 imprimable (SVG autonome, polices embarquées) avec le QR « tampon » d'un café de Liège.
// Usage : npx tsx scripts/ops/qr-cafe.ts <slug> [<slug>…] [--all] [--out <dossier>]   (défaut --out dist-print/qr/)
// Le QR encode https://wheres.coffee/fr/belgique/liege/<slug>/?scan=1 ; un fichier <slug>.svg par café.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { parseArgs } from 'node:util';
import { encode } from 'uqr';

const USAGE = 'qr-cafe <slug> [<slug>…] [--all] [--out <dossier>]';
const ROOT = path.resolve(import.meta.dirname, '../..');
const PAPIER = '#F5EDDA', ENCRE = '#1B1714', ORANGE = '#B8381F'; // Crema, Espresso, Tomate texte (petit corps sur papier)
const W = 105, H = 148, MARGE = 7, LARGEUR_UTILE = W - 2 * MARGE;

const lire = (p: string) => readFileSync(path.join(ROOT, p));
const b64 = (p: string) => lire(p).toString('base64');
const xml = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

// shortcut: largeur des glyphes estimée (Anton capitales ≈ 0,56 em (M, W larges), Inter ≈ 0,56 em) faute de métriques ; marge prudente, vérifier à l'œil un nom très large.
const ANTON_EM = 0.56, INTER_EM = 0.56;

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

/** QR en un seul path (1 unité = 1 module), zone calme de 4 modules sur fond blanc. */
function qr(url: string, x: number, y: number, cote: number): string {
  const { data, size } = encode(url, { ecc: 'Q', border: 0 });
  const total = size + 8, m = cote / total;
  let d = '';
  data.forEach((ligne, r) => ligne.forEach((noir, c) => { if (noir) d += `M${c + 4} ${r + 4}h1v1h-1z`; }));
  return `<rect x="${x}" y="${y}" width="${cote}" height="${cote}" fill="#FFFFFF" stroke="${ENCRE}" stroke-width="0.3"/>
  <path transform="translate(${x} ${y}) scale(${m})" fill="${ENCRE}" shape-rendering="crispEdges" d="${d}"/>`;
}

/** Logo principal du kit (WHERE’S / COFFEE? et le grain) imbriqué en <svg> positionné. */
function logo(x: number, y: number, largeur: number): string {
  const src = lire('public/brand/logos/logo-primary.svg').toString().replace(/<title>.*?<\/title>/, '');
  const [, , vw, vh] = src.match(/viewBox="([^"]+)"/)![1].split(/\s+/).map(Number);
  return src.replace(/^<svg[^>]*>/, `<svg x="${(x).toFixed(2)}" y="${y}" width="${largeur}" height="${(largeur * vh / vw).toFixed(2)}" viewBox="0 0 ${vw} ${vh}">`);
}

function chevalet(c: { slug: string; nom: string }): string {
  const url = `https://wheres.coffee/fr/belgique/liege/${c.slug}/?scan=1`;
  const court = `wheres.coffee/fr/belgique/liege/${c.slug}`;
  const tailleUrl = Math.min(3, LARGEUR_UTILE / (court.length * INTER_EM));
  const logoL = 34, cote = 56; // logo 600 × 440 : 34 mm de large tiennent au-dessus du filet (y = 34)
  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="${W}mm" height="${H}mm" viewBox="0 0 ${W} ${H}">
  <title>${xml(c.nom)} — Where’s Coffee?</title>
  <style>
    @font-face { font-family: 'Anton'; src: url(data:font/woff2;base64,${b64('public/fonts/anton-latin.woff2')}) format('woff2'); }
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

const { values, positionals } = parseArgs({ options: { all: { type: 'boolean' }, out: { type: 'string', default: 'dist-print/qr/' }, help: { type: 'boolean' } }, allowPositionals: true });
if (values.help || (!values.all && positionals.length === 0)) { console.log(USAGE); process.exit(values.help ? 0 : 2); }

const cafes: { slug: string; nom: string }[] = JSON.parse(lire('data/liege/candidats.json').toString());
const inconnus = positionals.filter((s) => !cafes.some((c) => c.slug === s));
if (inconnus.length) { console.error(`✗ slug inconnu dans data/liege/candidats.json : ${inconnus.join(', ')}`); process.exit(1); }

const choisis = values.all ? cafes : positionals.map((s) => cafes.find((c) => c.slug === s)!);
mkdirSync(values.out!, { recursive: true });
for (const c of choisis) {
  const f = path.join(values.out!, `${c.slug}.svg`);
  writeFileSync(f, chevalet(c));
  console.log(`✓ ${f}`);
}
