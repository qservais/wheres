// Extrait les images data URI du brief (bloc ASSETS) vers brand/reference/ en PNG.
// Usage : node scripts/extract-brand.mjs [chemin/brief.html]   (prérequis : npm --prefix brand install)
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';
import { homedir } from 'node:os';

const require = createRequire(new URL('../brand/package.json', import.meta.url));
const sharp = require('sharp');

const brief = process.argv[2] ?? `${homedir()}/Downloads/wheres-coffee-brief.html`;
const out = new URL('../brand/reference/', import.meta.url);
mkdirSync(out, { recursive: true });

const html = readFileSync(brief, 'utf8');
const assets = JSON.parse(html.match(/const ASSETS = (\{.*?\});/s)[1]);
for (const [key, { filename, data }] of Object.entries(assets)) {
  const buf = Buffer.from(data.split(',')[1], 'base64');
  const name = filename.replace(/\.\w+$/, '.png');
  await sharp(buf).png().toFile(new URL(name, out).pathname);
  const { width, height } = await sharp(buf).metadata();
  console.log(`${key} → brand/reference/${name} (${width}×${height})`);
}
writeFileSync(new URL('SOURCE.txt', out), `Extrait de ${brief.replace(homedir(), '~')} (bloc ASSETS) le ${new Date().toISOString().slice(0, 10)}.\n`);
