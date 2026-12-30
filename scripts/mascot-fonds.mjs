// Le papier découpé sous les grains de la couverture : la silhouette Crema de chaque dessin, avec un liseré de 2,5 px, comme un sticker.
// Les dessins d'origine sont des traits sans fond ; posés sur une photo ou sur le Cobalt, le décor passait au travers.
//   node scripts/mascot-fonds.mjs      # réécrit public/motion/fonds/ depuis public/motion/ et public/brand/mascots/
import { mkdirSync, readFileSync } from 'node:fs';
import sharp from 'sharp';

const CREMA = [245, 237, 218], S = 2, R = 5 * S, LISERE = 2.5 * S; // R : un trait ouvert de moins de 10 px est refermé
const manifest = JSON.parse(readFileSync('src/scripts/mascot-manifest.json', 'utf8'));
const poses = [
  ...['stamp', 'lookout', 'celebrate', 'orient'].flatMap((id) => { const m = manifest.find((x) => x.id === id); return [[`${id}-still`, m.still, 1], [id, m.sprite, m.frames]]; }),
  ...['02-explore', '04-nearby', '05-coffee-break', '08-collection', '13-photo', '15-review', '16-approved', '18-latte', '20-cups', '29-grind'].map((n) => [n, `/brand/mascots/${n}.svg`, 1]),
];
/** Distance au carré jusqu'au pixel marqué le plus proche, bornée : un disque suffit ici. */
const disque = (r) => { const o = []; for (let y = -Math.ceil(r); y <= r; y++) for (let x = -Math.ceil(r); x <= r; x++) if (x * x + y * y <= r * r) o.push([x, y]); return o; };
const grossir = (src, w, h, r) => { const out = new Uint8Array(w * h), d = disque(r);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (src[y * w + x]) for (const [dx, dy] of d) { const X = x + dx, Y = y + dy; if (X >= 0 && Y >= 0 && X < w && Y < h) out[Y * w + X] = 1; }
  return out; };

mkdirSync('public/motion/fonds', { recursive: true });
for (const [nom, src, frames] of poses) {
  const h = 256 * S, w = 256 * S * frames, marge = R + 2;
  const encre = await sharp(`public${src}`, { density: 72 * S }).resize(w, h, { fit: 'fill' }).ensureAlpha().extractChannel(3).raw().toBuffer();
  const sortie = Buffer.alloc(w * h * 4);
  for (let f = 0; f < frames; f++) {
    const W = h + 2 * marge, trait = new Uint8Array(W * W);
    for (let y = 0; y < h; y++) for (let x = 0; x < h; x++) if (encre[y * w + f * h + x] > 96) trait[(y + marge) * W + x + marge] = 1;
    const gros = grossir(trait, W, W, R), dehors = new Uint8Array(W * W), pile = [0];
    dehors[0] = 1;
    while (pile.length) { const p = pile.pop(), x = p % W, y = (p - x) / W; for (const [X, Y] of [[x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]]) { const q = Y * W + X; if (X >= 0 && Y >= 0 && X < W && Y < W && !gros[q] && !dehors[q]) { dehors[q] = 1; pile.push(q); } } }
    const vide = grossir(dehors, W, W, R - LISERE); // on revient vers le trait en gardant le liseré
    for (let y = 0; y < h; y++) for (let x = 0; x < h; x++) if (!vide[(y + marge) * W + x + marge]) { const o = (y * w + f * h + x) * 4; sortie[o] = CREMA[0]; sortie[o + 1] = CREMA[1]; sortie[o + 2] = CREMA[2]; sortie[o + 3] = 255; }
  }
  const { size } = await sharp(sortie, { raw: { width: w, height: h, channels: 4 } }).resize(w / S * 1.5, h / S * 1.5).webp({ quality: 40, alphaQuality: 80 }).toFile(`public/motion/fonds/${nom}.webp`);
  console.log(nom, size);
}
