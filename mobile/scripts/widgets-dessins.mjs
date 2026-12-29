// Dessins des widgets de l'iPhone, tirés de public/brand sans les redessiner. Depuis la racine : node mobile/scripts/widgets-dessins.mjs
//   <pose>-coupe : le personnage découpé aux ciseaux dans du papier Crema, pour se lire sur tout aplat, de jour comme de nuit.
//   Silhouette-… : la même découpe en une encre, traits évidés, pour l'écran verrouillé (iOS n'y lit que l'opacité).
//   Exemple-… : des stickers publics pour la galerie d'ajout, avec la marge de papier que Decoupe.swift donne aux vrais.
// Les poses au trait seul et « Silhouette » viennent de scripts/brand-png.mjs.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import sharp from 'sharp';

const brand = new URL('../../public/brand/', import.meta.url);
const assets = new URL('../ios/App/Widget/Assets.xcassets/', import.meta.url);
const CREMA = [0xf5, 0xed, 0xda], BLANC = [0xff, 0xfd, 0xf7]; // le papier clair des stickers de l'app

function save(name, png, intent) {
  const to = new URL(`${name}.imageset/`, assets);
  mkdirSync(to, { recursive: true });
  const file = `${name.toLowerCase()}.png`;
  writeFileSync(new URL(file, to), png);
  writeFileSync(new URL('Contents.json', to), JSON.stringify({ images: [{ filename: file, idiom: 'universal', scale: '3x' }], info: { author: 'xcode', version: 1 }, ...(intent && { properties: { 'template-rendering-intent': intent } }) }, null, 2) + '\n');
}

/** Le dehors : tout ce qu'on atteint depuis le bord sans passer un pixel plein. */
function outside(full, w, h) {
  const out = new Uint8Array(w * h), todo = [];
  const push = (p) => { if (!out[p] && !full[p]) { out[p] = 1; todo.push(p); } };
  for (let x = 0; x < w; x++) { push(x); push((h - 1) * w + x); }
  for (let y = 0; y < h; y++) { push(y * w); push(y * w + w - 1); }
  while (todo.length) { const p = todo.pop(), x = p % w; if (x) push(p - 1); if (x < w - 1) push(p + 1); if (p >= w) push(p - w); if (p < w * (h - 1)) push(p + w); }
  return out;
}

/** Le papier : le dessin fermé, plus `margin` pixels autour, bord adouci. `one` : le papier seul, en blanc, l'encre évidée. */
async function cutout(svg, size, margin, { one = false, color = CREMA, trim = true } = {}) {
  const inner = size - 2 * margin - 4, pad = margin + 2;
  const art = await (trim ? sharp(svg, { density: 400 }).trim() : sharp(svg)).resize(inner, inner, { fit: 'contain', background: '#0000' }).extend({ top: pad, bottom: pad, left: pad, right: pad, background: '#0000' }).ensureAlpha().raw().toBuffer({ resolveWithObject: true });
  const { width: w, height: h } = art.info, ink = new Uint8Array(w * h);
  for (let p = 0; p < ink.length; p++) ink[p] = art.data[p * 4 + 3] > 40 ? 1 : 0;
  const near = new Float32Array(w * h).fill(99), r = Math.ceil(margin) + 1;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (ink[y * w + x]) for (let dy = -r; dy <= r; dy++) for (let dx = -r; dx <= r; dx++) {
    const X = x + dx, Y = y + dy, d = Math.hypot(dx, dy); if (X >= 0 && Y >= 0 && X < w && Y < h && d < near[Y * w + X]) near[Y * w + X] = d;
  }
  const out = outside(near.map((d) => (d <= margin ? 1 : 0)), w, h), paper = Buffer.alloc(w * h * 4);
  for (let p = 0; p < w * h; p++) {
    paper.set(color, p * 4);
    paper[p * 4 + 3] = out[p] ? Math.round(255 * Math.max(0, Math.min(1, margin + 1 - near[p]))) : 255;
  }
  if (one) {
    for (let p = 0; p < w * h; p++) paper.set([255, 255, 255, Math.round((paper[p * 4 + 3] * (255 - art.data[p * 4 + 3])) / 255)], p * 4);
    return sharp(paper, { raw: { width: w, height: h, channels: 4 } }).png().toBuffer();
  }
  return sharp(paper, { raw: { width: w, height: h, channels: 4 } }).composite([{ input: art.data, raw: { width: w, height: h, channels: 4 } }]).png({ palette: true }).toBuffer();
}

for (const [name, pose] of [['Mascotte', '04-nearby'], ['Pause', '05-coffee-break'], ['Guet', '17-lookout'], ['Collection', '08-collection'], ['Ferme', '23-closed']])
  save(`${name}-coupe`, await cutout(readFileSync(new URL(`mascots/${pose}.svg`, brand)), 396, 8));

for (const [name, pose] of [['Silhouette-guet', '17-lookout'], ['Silhouette-collection', '08-collection']])
  save(name, await cutout(readFileSync(new URL(`mascots/${pose}.svg`, brand)), 168, 5, { one: true }), 'template');

for (const [name, file] of [['outremeuse', '07-outremeuse'], ['weekend', '28-weekend-cafe'], ['tampon', '36-premier-tampon'], ['pepites', '22-pepites'], ['flatwhite', '38-flat-white'], ['cafedabord', '14-cafe-dabord']])
  save(`Exemple-${name}`, await cutout(readFileSync(new URL(`stickers/png/${file}.png`, brand)), 390, 12, { color: BLANC, trim: false }));

console.log('Dessins des widgets : prêts');
